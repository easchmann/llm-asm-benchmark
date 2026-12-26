/*
 * void axpy(long n, double a, const double *x, double *y);
 *
 * System V AMD64 ABI:  n in %rdi, a in %xmm0, x in %rsi, y in %rdx.
 * Computes y[i] = a*x[i] + y[i] for i = 0 .. n-1.
 *
 * Implementation: 4-wide AVX loop for floor(n/4) blocks of 4 doubles,
 * then a scalar SSE2 tail for the 0..3 remaining elements.
 * No calls, no stack use, no callee-saved registers touched.
 */

	.text
	.globl	axpy
	.type	axpy, @function

axpy:
	testq	%rdi, %rdi		/* cheap insurance: n <= 0 -> return */
	jle	.Ldone

	/* broadcast a: %ymm0 = [a, a, a, a] */
	vmovddup	%xmm0, %xmm0		/* %xmm0 = [a, a], upper 128 = 0 */
	vinsertf128	$1, %xmm0, %ymm0, %ymm0	/* copy low 128 into high 128 */

	cmpq	$4, %rdi
	jb	.Ltail			/* fewer than 4 elements -> tail only */

	.p2align 4
.Lloop:
	vmovupd	(%rsi), %ymm1		/* 4 x elements */
	vmovupd	(%rdx), %ymm2		/* 4 y elements */
	vmulpd	%ymm1, %ymm0, %ymm1	/* a * x */
	vaddpd	%ymm2, %ymm1, %ymm2	/* a * x + y */
	vmovupd	%ymm2, (%rdx)		/* store y */
	addq	$32, %rsi
	addq	$32, %rdx
	subq	$4, %rdi
	cmpq	$4, %rdi
	jae	.Lloop

.Ltail:
	testq	%rdi, %rdi
	jz	.Ldone			/* n mod 4 == 0 -> nothing left */

.Ltailloop:
	vmovsd	(%rsi), %xmm1
	vmovsd	(%rdx), %xmm2
	vmulsd	%xmm0, %xmm1, %xmm1	/* a * x (scalar, low lane of %xmm0 = a) */
	vaddsd	%xmm2, %xmm1, %xmm2	/* a * x + y */
	vmovsd	%xmm2, (%rdx)
	addq	$8, %rsi
	addq	$8, %rdx
	subq	$1, %rdi
	jnz	.Ltailloop

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
