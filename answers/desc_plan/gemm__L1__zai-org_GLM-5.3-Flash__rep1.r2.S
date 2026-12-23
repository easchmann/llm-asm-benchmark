# void gemm(long ni, long nj, long nk, double alpha, double beta,
#            double *C, const double *A, const double *B)
#
# System V AMD64, GNU as, AT&T syntax.  AVX/AVX2 only (no AVX-512, no FMA).
#
# for each row i:
#   C[i][j] <- beta * C[i][j]
#   for k:  C[i][j] <- C[i][j] + alpha * A[i][k] * B[k][j]

	.text
	.globl	gemm
	.type	gemm, @function
gemm:
	push	%rbx
	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15

	# Incoming: rdi=ni  rsi=nj  rdx=nk  xmm0=alpha  xmm1=beta
	#           rcx=C   r8=A    r9=B
	mov	%rcx, %r13		# r13 = C base (walking row pointer)
	mov	%r8,  %r12		# r12 = A base (walking row pointer)
	mov	%r9,  %rbp		# rbp = B base
	mov	%rdx, %rbx
	shl	$3, %rbx		# rbx = nk*8        (A row stride, bytes)
	mov	%rsi, %r14
	shl	$3, %r14		# r14 = nj*8        (C/B row stride, bytes)
	mov	%rsi, %r8
	shr	$2, %r8
	shl	$5, %r8			# r8  = 32*(nj>>2)  (vector part of a row, bytes)
	mov	%rsi, %r9
	and	$3, %r9			# r9  = nj & 3      (tail element count)

	vbroadcastsd %xmm0, %ymm3		# ymm3 = alpha (all lanes)
	vbroadcastsd %xmm1, %ymm4		# ymm4 = beta  (all lanes)

	# Build tail mask: lane j active (all ones) iff r > j, r = nj & 3.
	test	%r9, %r9
	jz	.Lno_mask
	vcvtsi2sdq %r9, %xmm6, %xmm6
	vbroadcastsd %xmm6, %ymm5
	vmovupd	.Lidx(%rip), %ymm7		# lane indices {0.0,1.0,2.0,3.0}
	vcmppd	$14, %ymm7, %ymm5, %ymm5	# _CMP_GT_OS: ymm5 = mask
.Lno_mask:
.Lrow:
	# Reset the k counter from nk (kept in rbx as nk*8) for every row.
	mov	%rbx, %r15
	shr	$3, %r15		# r15 = nk

	mov	%rbp, %r10		# r10 = B row pointer for current k
	mov	%r12, %r11		# r11 = walk pointer into A[i], 8 bytes per k

	# ---- (a) beta scaling of row i of C ----
	mov	%r13, %rcx
	lea	(%r13,%r8), %rdx	# end of vector part of C row
.Lbeta_vec:
	cmp	%rdx, %rcx
	jae	.Lbeta_tail
	vmovupd	(%rcx), %ymm1
	vmulpd	%ymm4, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx)
	add	$32, %rcx
	jmp	.Lbeta_vec
.Lbeta_tail:
	test	%r9, %r9
	jz	.Lk_loop
	lea	(%r13,%r8), %rcx
	vmaskmovpd (%rcx), %ymm5, %ymm1
	vmulpd	%ymm4, %ymm1, %ymm1
	vmaskmovpd %ymm1, %ymm5, (%rcx)

	# ---- (b) accumulation over k ----
.Lk_loop:
	test	%r15, %r15
	jz	.Lrow_end
	vbroadcastsd (%r11), %ymm0	# ymm0 = A[i][k] in all lanes
	vmulpd	%ymm3, %ymm0, %ymm0	# ymm0 = alpha * A[i][k]
	add	$8, %r11
.Linner:
	mov	%r13, %rcx		# C walk pointer
	lea	(%r13,%r8), %rax	# end of vector part of C row
	mov	%r10, %rdx		# B walk pointer (row k of B)
.Linner_vec:
	cmp	%rax, %rcx
	jae	.Linner_tail
	vmovupd	(%rdx), %ymm2
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	(%rcx), %ymm1
	vaddpd	%ymm2, %ymm1, %ymm1
	vmovupd	%ymm1, (%rcx)
	add	$32, %rcx
	add	$32, %rdx
	jmp	.Linner_vec
.Linner_tail:
	test	%r9, %r9
	jz	.Linner_done
	lea	(%r10,%r8), %rdx
	lea	(%r13,%r8), %rcx
	vmaskmovpd (%rdx), %ymm5, %ymm2		# B tail (masked load)
	vmulpd	%ymm0, %ymm2, %ymm2
	vmaskmovpd (%rcx), %ymm5, %ymm1		# C tail (masked load)
	vaddpd	%ymm2, %ymm1, %ymm1
	vmaskmovpd %ymm1, %ymm5, (%rcx)		# C tail (masked store)
.Linner_done:
	add	%r14, %r10		# next B row (nj*8 bytes further)
	dec	%r15
	jnz	.Lk_loop
.Lrow_end:
	add	%rbx, %r12		# next A row (nk*8 bytes further)
	add	%r14, %r13		# next C row (nj*8 bytes further)
	dec	%rdi
	jnz	.Lrow

	vzeroupper
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	# .size must be evaluated while still in .text, before switching
	# to .rodata, so that (.-gemm) is a constant.
	.size	gemm, .-gemm

	.section .rodata
	.align 32
.Lidx:
	.double	0.0
	.double	1.0
	.double	2.0
	.double	3.0
