# mm2.S
#
# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)
#
# System V AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: 16(%rbp) = B, 24(%rbp) = C, 32(%rbp) = D
#
# tmp  = alpha * A(ni x nk) * B(nk x nj)
# D    = beta * D + tmp(ni x nj) * C(nj x nl)   (D updated in place)
#
# GNU assembler, AT&T syntax. Uses AVX/AVX2 (256-bit) with scalar tails
# for elements not multiple of 4.

	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	push	%rbp
	mov	%rsp, %rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Fixed frame: B at 16(%rbp), C at 24(%rbp), D at 32(%rbp)
	mov	%rdi, %r13		# r13 = ni
	mov	%rsi, %r14		# r14 = nj
	mov	%rdx, %r12		# r12 = nk
	mov	%rcx, %r15		# r15 = nl

	# %r8 = tmp (already), %r9 = A (already)
	# %xmm0 = alpha, %xmm1 = beta (kept in registers)

############################################################################
# Phase 1: tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]
# Row-wise rank-1 updates over k. B base is reloaded for every row i.
############################################################################
	mov	%r13, %rdi		# rdi = i (counts down)
.L1i:
	mov	16(%rbp), %r10		# r10 = B base (reset for each i)

	# --- zero tmp row i (vector part) ---
	vxorpd	%ymm15, %ymm15, %ymm15
	vxorpd	%xmm6, %xmm6, %xmm6	# scalar zero
	mov	%r8, %rcx		# rcx = tmp row pointer
	mov	%r14, %rsi
	shr	$2, %rsi		# nj / 4 full ymm stores
	je	.Lz2			# nj < 4: no full vectors
.Lzv:
	vmovupd	%ymm15, (%rcx)
	add	$32, %rcx
	dec	%rsi
	jnz	.Lzv
.Lz2:
	# --- zero tmp row i (tail, up to 3 doubles) ---
	mov	%r14, %rsi
	and	$3, %rsi
	je	.Lzt_done
.Lzt:
	vmovsd	%xmm6, (%rcx)
	add	$8, %rcx
	dec	%rsi
	jnz	.Lzt
.Lzt_done:

	# --- k loop: tmp_row_i += (alpha*A[i][k]) * B_row_k ---
	xor	%rdx, %rdx		# rdx = k
.L1k:
	vmulsd	(%r9,%rdx,8), %xmm0, %xmm2   # xmm2 = alpha * A[i][k]
	vbroadcastsd %xmm2, %ymm3           # ymm3 = {a,a,a,a}

	mov	%r10, %rax		# rax = B row k (advances)
	mov	%r8, %rcx		# rcx = tmp row (advances)
	mov	%r14, %rsi
	shr	$2, %rsi		# vector trip count
	je	.L1vt
.L1v:
	vmovupd	(%rax), %ymm5
	vmovupd	(%rcx), %ymm6
	vmulpd	%ymm3, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm6, %ymm6
	vmovupd	%ymm6, (%rcx)
	add	$32, %rax
	add	$32, %rcx
	dec	%rsi
	jnz	.L1v
.L1vt:
	# --- scalar tail over j ---
	mov	%r14, %rsi
	and	$3, %rsi
	je	.L1t_done
.L1t:
	vmovsd	(%rax), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	(%rcx), %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx)
	add	$8, %rax
	add	$8, %rcx
	dec	%rsi
	jnz	.L1t
.L1t_done:
	# advance B by one full row (nj doubles)
	mov	%r14, %rax
	shl	$3, %rax
	add	%rax, %r10
	inc	%rdx
	cmp	%r12, %rdx		# k < nk ?
	jb	.L1k

	# advance tmp and A to next row
	mov	%r14, %rax
	shl	$3, %rax
	add	%rax, %r8		# tmp += 8*nj
	mov	%r12, %rax
	shl	$3, %rax
	add	%rax, %r9		# A += 8*nk
	dec	%rdi
	jnz	.L1i

############################################################################
# Phase 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k] * C[k][j]
############################################################################
	vbroadcastsd %xmm1, %ymm4	# ymm4 = {beta,beta,beta,beta}

	# reset r8 = tmp base (it currently points to end of tmp)
	mov	%r13, %rax
	imul	%r14, %rax		# ni * nj
	shl	$3, %rax
	sub	%rax, %r8

	# r9 = D base pointer (stack argument)
	mov	32(%rbp), %r9

	mov	%r13, %rdi		# rdi = i (counts down)
.L2i:
	mov	24(%rbp), %r10		# r10 = C base (reset for each i)
	mov	%r9, %r11		# r11 = D row base for this i

	# --- scale D row i by beta (vector part) ---
	mov	%r11, %rcx
	mov	%r15, %rsi
	shr	$2, %rsi
	je	.L2sz
.L2sv:
	vmovupd	(%rcx), %ymm5
	vmulpd	%ymm4, %ymm5, %ymm5
	vmovupd	%ymm5, (%rcx)
	add	$32, %rcx
	dec	%rsi
	jnz	.L2sv
.L2sz:
	# --- scale tail ---
	mov	%r15, %rsi
	and	$3, %rsi
	je	.L2st_done
.L2st:
	vmovsd	(%rcx), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5
	vmovsd	%xmm5, (%rcx)
	add	$8, %rcx
	dec	%rsi
	jnz	.L2st
.L2st_done:

	# --- k loop over nj: D_row_i += tmp[i][k] * C_row_k ---
	xor	%rdx, %rdx		# rdx = k
.L2k:
	vmovsd	(%r8,%rdx,8), %xmm2	# xmm2 = tmp[i][k]
	vbroadcastsd %xmm2, %ymm3

	mov	%r9, %rax		# rax = D row (advances)
	mov	%r10, %rcx		# rcx = C row (advances)
	mov	%r15, %rsi
	shr	$2, %rsi
	je	.L2vt
.L2v:
	vmovupd	(%rax), %ymm5
	vmovupd	(%rcx), %ymm6
	vmulpd	%ymm3, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm5, %ymm5
	vmovupd	%ymm5, (%rax)
	add	$32, %rax
	add	$32, %rcx
	dec	%rsi
	jnz	.L2v
.L2vt:
	# --- scalar tail over j ---
	mov	%r15, %rsi
	and	$3, %rsi
	je	.L2t_done
.L2t:
	vmovsd	(%rcx), %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vaddsd	(%rax), %xmm6, %xmm6
	vmovsd	%xmm6, (%rax)
	add	$8, %rax
	add	$8, %rcx
	dec	%rsi
	jnz	.L2t
.L2t_done:
	# advance C by one full row (nl doubles)
	mov	%r15, %rax
	shl	$3, %rax
	add	%rax, %r10
	inc	%rdx
	cmp	%r14, %rdx		# k < nj ?
	jb	.L2k

	# advance tmp and D to next row
	mov	%r14, %rax
	shl	$3, %rax
	add	%rax, %r8		# tmp += 8*nj
	mov	%r15, %rax
	shl	$3, %rax
	add	%rax, %r9		# D += 8*nl
	dec	%rdi
	jnz	.L2i

	# epilogue
	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	ret
	.size	mm2, .-mm2
