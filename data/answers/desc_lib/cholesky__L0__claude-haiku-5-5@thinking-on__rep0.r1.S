	.text
	.globl	cholesky
	.type	cholesky, @function
/*
 * long cholesky(long n, double *A)
 * rdi = n, rsi = A
 * Uses only caller-saved registers, no stack, no calls.
 * Scalar SSE2 arithmetic in the same operation order as the reference,
 * with no FMA, so the rounding matches.
 */
cholesky:
	movq	%rdi, %rdx
	shlq	$3, %rdx			/* rdx = row stride in bytes = n*8 */
	xorl	%r8d, %r8d			/* r8  = j = 0 */
	movq	%rsi, %r11			/* r11 = row j pointer = A */
	xorpd	%xmm1, %xmm1			/* xmm1 = 0.0 */

.Lj_loop:
	cmpq	%rdi, %r8
	jge	.Ldone_ok

	/* d = A[j*n + j] */
	movsd	(%r11,%r8,8), %xmm0

	/* for k in [0, j): d -= A[j*n+k]^2 */
	xorl	%r10d, %r10d
	jmp	.Lk1_check
.Lk1_body:
	movsd	(%r11,%r10,8), %xmm2
	mulsd	%xmm2, %xmm2
	subsd	%xmm2, %xmm0
	incq	%r10
.Lk1_check:
	cmpq	%r8, %r10
	jl	.Lk1_body

	/* if (!(d > 0.0)) return j+1  (NaN also fails) */
	comisd	%xmm1, %xmm0
	jbe	.Lfail

	/* d = sqrt(d); A[j*n+j] = d */
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, (%r11,%r8,8)

	/* for i in [j+1, n) */
	leaq	(%r11,%rdx), %rax		/* rax = row i pointer (row j+1) */
	leaq	1(%r8), %r9			/* r9  = i = j+1 */
	jmp	.Li_check
.Li_body:
	movsd	(%rax,%r8,8), %xmm2		/* s = A[i*n+j] */
	xorl	%r10d, %r10d
	jmp	.Lkk_check
.Lkk_body:
	movsd	(%rax,%r10,8), %xmm3		/* A[i*n+k] */
	movsd	(%r11,%r10,8), %xmm4		/* A[j*n+k] */
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm2			/* s -= A[i*n+k]*A[j*n+k] */
	incq	%r10
.Lkk_check:
	cmpq	%r8, %r10
	jl	.Lkk_body

	divsd	%xmm0, %xmm2			/* s / d */
	movsd	%xmm2, (%rax,%r8,8)		/* A[i*n+j] = s/d */

	addq	%rdx, %rax
	incq	%r9
.Li_check:
	cmpq	%rdi, %r9
	jl	.Li_body

	/* next j */
	addq	%rdx, %r11
	incq	%r8
	jmp	.Lj_loop

.Ldone_ok:
	xorl	%eax, %eax
	ret

.Lfail:
	leaq	1(%r8), %rax
	ret

	.size	cholesky, .-cholesky
	.section	.note.GNU-stack,"",@progbits
