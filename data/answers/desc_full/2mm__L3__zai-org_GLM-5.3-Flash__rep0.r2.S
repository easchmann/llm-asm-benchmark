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
# All matrices stored row-major. Uses AVX (256-bit) instructions with
# scalar epilogue handling for non-multiple-of-4 column counts.
# GNU assembler, AT&T syntax, System V AMD64 ABI.
#
# Note: the previous version's epilogue restored the callee-saved registers
# in the wrong order (rsp was left pointing at the bottom of the saved
# registers instead of the top), corrupting the caller's registers and
# producing wrong results. That is fixed here: rsp is positioned right
# below the most recently pushed register before popping.
# -----------------------------------------------------------------------------
	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	push	%rbp				# saves rbp; rsp = rbp-8
	mov	%rsp, %rbp			# rbp points at saved rbp
	push	%rbx				# at [rbp-40]
	push	%r12				# at [rbp-32]
	push	%r13				# at [rbp-24]
	push	%r14				# at [rbp-16]
	push	%r15				# at [rbp-8]
	sub	$56, %rsp			# scratch area for alpha/beta

	# ---- save scalars and make broadcast copies ----
	movsd	%xmm0, 32(%rsp)			# alpha
	movsd	%xmm1, 40(%rsp)			# beta
	movsd	32(%rsp), %xmm4			# xmm4 = alpha (scalar)
	vbroadcastsd %xmm4, %ymm3		# ymm3 = alpha broadcast
	movsd	40(%rsp), %xmm5			# xmm5 = beta (scalar)
	vbroadcastsd %xmm5, %ymm2		# ymm2 = beta broadcast

	# ---- roll arguments into registers ----
	mov	%rdi, %rbx			# rbx = ni
	mov	%rsi, %r12			# r12 = nj
	mov	%rdx, %r13			# r13 = nk
	mov	%rcx, %r14			# r14 = nl
	mov	%r8,  %rdi			# rdi = tmp
	mov	%r9,  %rsi			# rsi = A
	mov	16(%rbp), %rdx			# rdx = B
	mov	24(%rbp), %r15			# r15 = C base (stash on stack)
	mov	32(%rbp), %r8			# r8  = D
	mov	%r15, 16(%rsp)			# keep C base on stack for phase 2

# =============================================================================
# Phase 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
# =============================================================================
	xor	%r15d, %r15d			# i = 0
.L1_i_loop:
	cmp	%rbx, %r15			# i < ni ?
	jae	.L1_done

	# r9  = &A[i][0]
	mov	%r15, %rax
	imul	%r13, %rax			# i * nk
	shl	$3, %rax
	add	%rsi, %rax
	mov	%rax, %r9

	# r11 = &tmp[i][0]
	mov	%r15, %rax
	imul	%r12, %rax			# i * nj
	shl	$3, %rax
	add	%rdi, %rax
	mov	%rax, %r11

	xor	%r10d, %r10d			# j = 0
.L1_j4:
	lea	4(%r10), %rax			# j + 4 <= nj ?
	cmp	%r12, %rax
	ja	.L1_scal

	# ---- vectorized column block of 4 ----
	vxorpd	%ymm0, %ymm0, %ymm0		# acc = 0
	xor	%eax, %eax			# k = 0
.L1_k_loop:
	cmp	%r13, %rax			# k < nk ?
	jae	.L1_k_end
	movsd	(%r9,%rax,8), %xmm1		# A[i][k]
	vbroadcastsd %xmm1, %ymm1
	mov	%rax, %rcx
	imul	%r12, %rcx			# k * nj
	add	%r10, %rcx			# + j
	vmovupd	(%rdx,%rcx,8), %ymm6		# B[k][j..j+3]
	vmulpd	%ymm6, %ymm1, %ymm6		# A[i][k] * B[k][j..j+3]
	vaddpd	%ymm6, %ymm0, %ymm0
	inc	%rax
	jmp	.L1_k_loop
.L1_k_end:
	vmulpd	%ymm3, %ymm0, %ymm0		# scale by alpha
	vmovupd	%ymm0, (%r11,%r10,8)		# tmp[i][j..j+3]
	add	$4, %r10
	jmp	.L1_j4

.L1_scal:
	cmp	%r12, %r10			# j < nj ?
	jae	.L1_i_next

	# ---- scalar tail columns ----
	vxorpd	%xmm0, %xmm0, %xmm0		# acc = 0
	xor	%eax, %eax			# k = 0
.L1_sk_loop:
	cmp	%r13, %rax			# k < nk ?
	jae	.L1_sk_end
	movsd	(%r9,%rax,8), %xmm1		# A[i][k]
	mov	%rax, %rcx
	imul	%r12, %rcx			# k * nj
	add	%r10, %rcx			# + j
	vmovsd	(%rdx,%rcx,8), %xmm6		# B[k][j]
	vmulsd	%xmm6, %xmm1, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
	inc	%rax
	jmp	.L1_sk_loop
.L1_sk_end:
	vmulsd	%xmm4, %xmm0, %xmm0		# scale by alpha
	vmovsd	%xmm0, (%r11,%r10,8)		# tmp[i][j]
	inc	%r10
	jmp	.L1_scal

.L1_i_next:
	inc	%r15
	jmp	.L1_i_loop

.L1_done:

	# ---- restore C base pointer (clobbered in phase 1) ----
	mov	16(%rsp), %r9			# r9 = C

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
	shl	$3, %rax
	add	%rdi, %rax
	mov	%rax, %r11

	# rsi = &D[i][0]
	mov	%r15, %rax
	imul	%r14, %rax			# i * nl
	shl	$3, %rax
	add	%r8, %rax
	mov	%rax, %rsi

	xor	%r10d, %r10d			# l = 0 (column of D)
.L2_j4:
	lea	4(%r10), %rax			# l + 4 <= nl ?
	cmp	%r14, %rax
	ja	.L2_scal

	# ---- vectorized column block of 4 ----
	vmovupd	(%rsi,%r10,8), %ymm0		# load D[i][l..l+3]
	vmulpd	%ymm2, %ymm0, %ymm0		# * beta
	xor	%eax, %eax			# j = 0
.L2_k_loop:
	cmp	%r13, %rax			# j < nj ?
	jae	.L2_k_end
	movsd	(%r11,%rax,8), %xmm1		# tmp[i][j]
	vbroadcastsd %xmm1, %ymm1
	mov	%rax, %rcx
	imul	%r14, %rcx			# j * nl
	add	%r10, %rcx			# + l
	vmovupd	(%r9,%rcx,8), %ymm6		# C[j][l..l+3]
	vmulpd	%ymm6, %ymm1, %ymm6		# tmp[i][j] * C[j][l..l+3]
	vaddpd	%ymm6, %ymm0, %ymm0
	inc	%rax
	jmp	.L2_k_loop
.L2_k_end:
	vmovupd	%ymm0, (%rsi,%r10,8)		# store D[i][l..l+3]
	add	$4, %r10
	jmp	.L2_j4

.L2_scal:
	cmp	%r14, %r10			# l < nl ?
	jae	.L2_i_next

	# ---- scalar tail columns ----
	vxorpd	%xmm0, %xmm0, %xmm0		# acc = 0
	xor	%eax, %eax			# j = 0
.L2_sk_loop:
	cmp	%r13, %rax			# j < nj ?
	jae	.L2_sk_end
	movsd	(%r11,%rax,8), %xmm1		# tmp[i][j]
	mov	%rax, %rcx
	imul	%r14, %rcx			# j * nl
	add	%r10, %rcx			# + l
	vmovsd	(%r9,%rcx,8), %xmm6		# C[j][l]
	vmulsd	%xmm6, %xmm1, %xmm6
	vaddsd	%xmm6, %xmm0, %xmm0
	inc	%rax
	jmp	.L2_sk_loop
.L2_sk_end:
	vmovsd	(%rsi,%r10,8), %xmm7		# D[i][l]
	vmulsd	%xmm5, %xmm7, %xmm7		# * beta
	vaddsd	%xmm0, %xmm7, %xmm7		# + acc
	vmovsd	%xmm7, (%rsi,%r10,8)
	inc	%r10
	jmp	.L2_scal

.L2_i_next:
	inc	%r15
	jmp	.L2_i_loop

.L2_done:
	# ---- epilogue ----
	# position rsp just below the most recently pushed register (%r15 at
	# [rbp-8]) so the pops restore the callee-saved registers in the
	# correct inverse order of the pushes.
	lea	-8(%rbp), %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	mm2, .-mm2
