# -----------------------------------------------------------------------------
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# Computes:
#   tmp = alpha * (A * B)          (A: ni x nk, B: nk x nj, tmp: ni x nj)
#   D   = beta * D + tmp * C       (C: nj x nl, D: ni x nl)
#
# All matrices row-major. AVX (256-bit) inner loops over 4-element column
# blocks, scalar epilogues for leftover columns.
#
# Previous version's fatal bugs (fixed here):
#   1. The stack arguments B, C, D are the 8th/9th/10th parameters, so after
#      "push %rbp" they live at 16/24/32(%rbp) only when rbp is pushed first;
#      more importantly the epilogue's "lea -8(%rbp), %rsp" pointed below the
#      *first* pushed register, not the last, so the pops restored everything
#      shifted and the ret address was read from the wrong slot -> hang/crash.
#      This version uses only a fixed prologue/epilogue: 5 pushes, 5 pops.
#   2. Stack-argument offsets recomputed correctly: at entry the 8th integer
#      argument (B) is at 8(%rsp); each push shifts it up by 8.
# -----------------------------------------------------------------------------
	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# ---- roll arguments into registers ----
	mov	%rdi, %rbx			# rbx = ni
	mov	%rsi, %r12			# r12 = nj
	mov	%rdx, %r13			# r13 = nk
	mov	%rcx, %r14			# r14 = nl
	mov	%r8,  %rbp			# rbp = tmp
	mov	48(%rsp), %rdx			# rdx = B   (stack arg: 8(%rsp) at entry + 5*8)
	mov	56(%rsp), %r8			# r8  = C
	mov	64(%rsp), %rdi			# rdi = D
	# r9 = A (unchanged)

	# ---- broadcast constants (live across both phases, no calls) ----
	vbroadcastsd %xmm0, %ymm3		# ymm3 = alpha
	vbroadcastsd %xmm1, %ymm2		# ymm2 = beta
	vmovapd	%xmm0, %xmm4			# xmm4 = alpha (scalar)
	vmovapd	%xmm1, %xmm5			# xmm5 = beta  (scalar)

# =============================================================================
# Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# =============================================================================
	xor	%r15d, %r15d			# i = 0
.L1_i_loop:
	cmp	%rbx, %r15			# i < ni ?
	jae	.L1_i_done

	# rsi = &A[i][0]
	mov	%r15, %rax
	imul	%r13, %rax			# i * nk
	lea	(%r9,%rax,8), %rsi

	# r11 = &tmp[i][0]
	mov	%r15, %rax
	imul	%r12, %rax			# i * nj
	lea	(%rbp,%rax,8), %r11

	xor	%r10d, %r10d			# j = 0
.L1_j4:
	lea	4(%r10), %rax			# j + 4 <= nj ?
	cmp	%r12, %rax
	ja	.L1_tail

	# ---- vectorized column block of 4 ----
	vxorpd	%ymm0, %ymm0, %ymm0		# acc = 0
	xor	%eax, %eax			# k = 0
	mov	%r10, %rcx			# rcx = k*nj + j  (starts at j)
.L1_k_loop:
	cmp	%r13, %rax			# k < nk ?
	jae	.L1_k_end
	vbroadcastsd (%rsi,%rax,8), %ymm1	# A[i][k] -> all lanes
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1	# * B[k][j..j+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	add	%r14, %rcx			# += nj  (advance to row k+1)
	inc	%rax
	jmp	.L1_k_loop
.L1_k_end:
	vmulpd	%ymm3, %ymm0, %ymm0		# * alpha
	vmovupd	%ymm0, (%r11,%r10,8)		# tmp[i][j..j+3]
	add	$4, %r10
	jmp	.L1_j4

.L1_tail:
	cmp	%r12, %r10			# j < nj ?
	jae	.L1_i_next

	# ---- scalar tail columns ----
	vxorpd	%xmm0, %xmm0, %xmm0		# acc = 0
	xor	%eax, %eax			# k = 0
	mov	%r10, %rcx
.L1_sk_loop:
	cmp	%r13, %rax
	jae	.L1_sk_end
	vmovsd	(%rsi,%rax,8), %xmm1		# A[i][k]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1	# * B[k][j]
	vaddsd	%xmm1, %xmm0, %xmm0
	add	%r14, %rcx
	inc	%rax
	jmp	.L1_sk_loop
.L1_sk_end:
	vmulsd	%xmm4, %xmm0, %xmm0		# * alpha
	vmovsd	%xmm0, (%r11,%r10,8)		# tmp[i][j]
	inc	%r10
	jmp	.L1_tail

.L1_i_next:
	inc	%r15
	jmp	.L1_i_loop

.L1_i_done:

# =============================================================================
# Phase 2: D[i][l] = beta * D[i][l] + sum_j tmp[i][j] * C[j][l]
# =============================================================================
	xor	%r15d, %r15d			# i = 0
.L2_i_loop:
	cmp	%rbx, %r15			# i < ni ?
	jae	.L2_done

	# r11 = &tmp[i][0]
	mov	%r15, %rax
	imul	%r12, %rax			# i * nj
	lea	(%rbp,%rax,8), %r11

	# rsi = &D[i][0]
	mov	%r15, %rax
	imul	%r14, %rax			# i * nl
	lea	(%rdi,%rax,8), %rsi

	xor	%r10d, %r10d			# l = 0 (column of D)
.L2_l4:
	lea	4(%r10), %rax			# l + 4 <= nl ?
	cmp	%r14, %rax
	ja	.L2_tail

	# ---- vectorized column block of 4 ----
	vmovupd	(%rsi,%r10,8), %ymm0		# D[i][l..l+3]
	vmulpd	%ymm2, %ymm0, %ymm0		# * beta
	xor	%eax, %eax			# j = 0
	mov	%r10, %rcx			# rcx = j*nl + l  (starts at l)
.L2_k_loop:
	cmp	%r12, %rax			# j < nj ?
	jae	.L2_k_end
	vbroadcastsd (%r11,%rax,8), %ymm1	# tmp[i][j] -> all lanes
	vmulpd	(%r8,%rcx,8), %ymm1, %ymm1	# * C[j][l..l+3]
	vaddpd	%ymm1, %ymm0, %ymm0
	add	%r14, %rcx			# += nl  (advance to row j+1)
	inc	%rax
	jmp	.L2_k_loop
.L2_k_end:
	vmovupd	%ymm0, (%rsi,%r10,8)		# store D[i][l..l+3]
	add	$4, %r10
	jmp	.L2_l4

.L2_tail:
	cmp	%r14, %r10			# l < nl ?
	jae	.L2_i_next

	# ---- scalar tail columns ----
	vxorpd	%xmm0, %xmm0, %xmm0		# acc = 0
	xor	%eax, %eax			# j = 0
	mov	%r10, %rcx
.L2_sk_loop:
	cmp	%r12, %rax			# j < nj ?
	jae	.L2_sk_end
	vmovsd	(%r11,%rax,8), %xmm1		# tmp[i][j]
	vmulsd	(%r8,%rcx,8), %xmm1, %xmm1	# * C[j][l]
	vaddsd	%xmm1, %xmm0, %xmm0
	add	%r14, %rcx
	inc	%rax
	jmp	.L2_sk_loop
.L2_sk_end:
	vmovsd	(%rsi,%r10,8), %xmm7		# D[i][l]
	vmulsd	%xmm5, %xmm7, %xmm7		# * beta
	vaddsd	%xmm0, %xmm7, %xmm7		# + acc
	vmovsd	%xmm7, (%rsi,%r10,8)
	inc	%r10
	jmp	.L2_tail

.L2_i_next:
	inc	%r15
	jmp	.L2_i_loop

.L2_done:
	# ---- epilogue: exact inverse of the prologue ----
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	mm2, .-mm2
