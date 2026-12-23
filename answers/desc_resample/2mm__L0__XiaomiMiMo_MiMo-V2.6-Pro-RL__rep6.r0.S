	.file	"mm2.S"
/*
 * void mm2(long ni, long nj, long nk, long nl,
 *          double alpha, double beta,
 *          double *tmp, const double *A, const double *B,
 *          const double *C, double *D);
 *
 *   tmp = alpha * A * B        (ni x nk  *  nk x nj  -> ni x nj)
 *   D   = beta * D + tmp * C   (ni x nj  *  nj x nl  -> ni x nl)
 *
 * Row-major storage, System V AMD64 ABI, AVX/AVX2 only (no AVX-512).
 *
 * Register home of the parameters:
 *   rdi ni  rsi nj  rdx nk  rcx nl
 *   xmm0 alpha   xmm1 beta  (kept untouched all along)
 *   r8 tmp  r9 A  | stack: B, C, D
 *
 * Vectorisation: for a fixed row i and a fixed block of columns j..j+w-1,
 * the accumulator lanes are updated in order k = 0, 1, 2, ... so the
 * arithmetic (per element) is identical to the scalar C code.
 */

	.text
	.globl	mm2
	.type	mm2, @function
mm2:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# ni
	movq	%rsi, %r13		# nj
	movq	%rdx, %r14		# nk
	movq	%rcx, %r15		# nl
	movq	%r8,  %rbx		# tmp
	movq	%r9,  %rbp		# A
	# 6 pushes -> B = 56(%rsp), C = 64(%rsp), D = 72(%rsp)
	movq	56(%rsp), %r9		# B

	#-----------------------------------------------------------
	# Phase 1:  tmp[i][j] = sum_k (alpha*A[i][k]) * B[k][j]
	#-----------------------------------------------------------
	xorq	%rdi, %rdi		# i = 0
	movq	%rbp, %r8		# ptr to A[i][0]
	movq	%rbx, %rsi		# ptr to tmp[i][0]

.Li1:
	cmpq	%r12, %rdi
	jge	.Lp2
	movq	%r13, %rdx		# columns left in the row
	movq	%r9,  %r11		# ptr to B[0][j]

.Lj1:
	cmpq	$8, %rdx
	jge	.Lp1w8
	cmpq	$4, %rdx
	jge	.Lp1w4
	testq	%rdx, %rdx
	jz	.Li1next

	# ---- single column tail: width 1 ----
.Lp1w1:
	movq	%r8,  %rax		# &A[i][k]
	movq	%r11, %rcx		# &B[k][j]
	movq	%r14, %r10		# k counter = nk
	vxorpd	%xmm5, %xmm5, %xmm5
.Lp1w1k:
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * A[i][k]
	vmovsd	(%rcx), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5
	addq	$8, %rax
	leaq	(%rcx,%r13,8), %rcx	# -> B[k+1][j]
	decq	%r10
	jnz	.Lp1w1k
	vmovsd	%xmm5, (%rsi)
	decq	%rdx
	addq	$8, %rsi
	addq	$8, %r11
	jmp	.Lj1

	# ---- width 4 ----
.Lp1w4:
	movq	%r8,  %rax
	movq	%r11, %rcx
	movq	%r14, %r10
	vxorpd	%ymm5, %ymm5, %ymm5
.Lp1w4k:
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * A[i][k]
	vbroadcastsd	%xmm2, %ymm2
	vmovupd	(%rcx), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm4
	vaddpd	%ymm4, %ymm5, %ymm5
	addq	$8, %rax
	leaq	(%rcx,%r13,8), %rcx
	decq	%r10
	jnz	.Lp1w4k
	vmovupd	%ymm5, (%rsi)
	subq	$4, %rdx
	addq	$32, %rsi
	addq	$32, %r11
	jmp	.Lj1

	# ---- width 8 (two AVX accumulators) ----
.Lp1w8:
	movq	%r8,  %rax
	movq	%r11, %rcx
	movq	%r14, %r10
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
.Lp1w8k:
	vmovsd	(%rax), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2	# alpha * A[i][k]
	vbroadcastsd	%xmm2, %ymm2
	vmovupd	(%rcx), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm4
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	32(%rcx), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	addq	$8, %rax
	leaq	(%rcx,%r13,8), %rcx
	decq	%r10
	jnz	.Lp1w8k
	vmovupd	%ymm5, (%rsi)
	vmovupd	%ymm6, 32(%rsi)
	subq	$8, %rdx
	addq	$64, %rsi
	addq	$64, %r11
	jmp	.Lj1

.Li1next:
	leaq	(%r8,%r14,8), %r8	# next row of A
	leaq	(%rsi,%r13,8), %rsi	# next row of tmp
	incq	%rdi
	jmp	.Li1

	#-----------------------------------------------------------
	# Phase 2:  D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
	#-----------------------------------------------------------
.Lp2:
	movq	64(%rsp), %rbp		# C
	movq	72(%rsp), %r8		# D   (ptr to D[i][0])
	movq	%rbx, %rdi		# ptr to tmp[i][0] (row base)
	xorq	%rbx, %rbx		# i = 0

.Li2:
	cmpq	%r12, %rbx
	jge	.Ldone
	movq	%r15, %rdx		# columns left in the row
	movq	%r8,  %rsi		# ptr to D[i][j]
	movq	%rbp, %r11		# ptr to C[0][j]

.Lj2:
	cmpq	$8, %rdx
	jge	.Lp2w8
	cmpq	$4, %rdx
	jge	.Lp2w4
	testq	%rdx, %rdx
	jz	.Li2next

	# ---- width 1 ----
.Lp2w1:
	movq	%rdi, %rax		# &tmp[i][k]
	movq	%r11, %rcx		# &C[k][j]
	movq	%r13, %r10		# k counter = nj
	vmovsd	(%rsi), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5	# beta * D[i][j]
.Lp2w1k:
	vmovsd	(%rax), %xmm2
	vmovsd	(%rcx), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm5, %xmm5
	addq	$8, %rax
	leaq	(%rcx,%r15,8), %rcx	# -> C[k+1][j]
	decq	%r10
	jnz	.Lp2w1k
	vmovsd	%xmm5, (%rsi)
	decq	%rdx
	addq	$8, %rsi
	addq	$8, %r11
	jmp	.Lj2

	# ---- width 4 ----
.Lp2w4:
	movq	%rdi, %rax
	movq	%r11, %rcx
	movq	%r13, %r10
	vbroadcastsd	%xmm1, %ymm2	# beta
	vmovupd	(%rsi), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5	# beta * D[i][j..j+3]
.Lp2w4k:
	vmovsd	(%rax), %xmm2
	vbroadcastsd	%xmm2, %ymm2	# tmp[i][k]
	vmovupd	(%rcx), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm4
	vaddpd	%ymm4, %ymm5, %ymm5
	addq	$8, %rax
	leaq	(%rcx,%r15,8), %rcx
	decq	%r10
	jnz	.Lp2w4k
	vmovupd	%ymm5, (%rsi)
	subq	$4, %rdx
	addq	$32, %rsi
	addq	$32, %r11
	jmp	.Lj2

	# ---- width 8 ----
.Lp2w8:
	movq	%rdi, %rax
	movq	%r11, %rcx
	movq	%r13, %r10
	vbroadcastsd	%xmm1, %ymm2	# beta
	vmovupd	(%rsi), %ymm5
	vmulpd	%ymm2, %ymm5, %ymm5	# beta * D[i][j..j+3]
	vmovupd	32(%rsi), %ymm6
	vmulpd	%ymm2, %ymm6, %ymm6	# beta * D[i][j+4..j+7]
.Lp2w8k:
	vmovsd	(%rax), %xmm2
	vbroadcastsd	%xmm2, %ymm2	# tmp[i][k]
	vmovupd	(%rcx), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm4
	vaddpd	%ymm4, %ymm5, %ymm5
	vmovupd	32(%rcx), %ymm3
	vmulpd	%ymm2, %ymm3, %ymm4
	vaddpd	%ymm4, %ymm6, %ymm6
	addq	$8, %rax
	leaq	(%rcx,%r15,8), %rcx
	decq	%r10
	jnz	.Lp2w8k
	vmovupd	%ymm5, (%rsi)
	vmovupd	%ymm6, 32(%rsi)
	subq	$8, %rdx
	addq	$64, %rsi
	addq	$64, %r11
	jmp	.Lj2

.Li2next:
	leaq	(%rdi,%r13,8), %rdi	# next row of tmp
	leaq	(%r8,%r15,8), %r8	# next row of D
	incq	%rbx
	jmp	.Li2

.Ldone:
	vzeroupper
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	mm2, .-mm2
	.section	.note.GNU-stack,"",@progbits
