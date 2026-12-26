/*
 * void scal(long n, double a, double *x)
 *
 * System V calling convention:
 *   rdi = n, rsi = x, xmm0 = a
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
 * Uses AVX (256-bit, 4 doubles per vector) with an element-wise tail.
 */
	.text
	.globl	scal
	.type	scal, @function
scal:
	/* ymm0 = { a, a, a, a }  (AVX2 broadcast; low xmm0 lane still = a) */
	vbroadcastsd	%xmm0, %ymm0

	xorl	%ecx, %ecx		/* rcx = i = 0 */
	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & -4: end of vector part */

	/* ---- vector loop: 4 doubles per iteration ---- */
.Lvec:
	cmpq	%rax, %rcx
	jge	.Ltail
	vmovupd	(%rsi,%rcx,8), %ymm1	/* load x[i..i+3] */
	vmulpd	%ymm0, %ymm1, %ymm1	/* multiply by a */
	vmovupd	%ymm1, (%rsi,%rcx,8)	/* store x[i..i+3] */
	addq	$4, %rcx
	jmp	.Lvec

	/* ---- scalar tail loop: remaining 0..3 elements ---- */
.Ltail:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1	/* load x[i] */
	vmulsd	%xmm0, %xmm1, %xmm1	/* multiply by a */
	vmovsd	%xmm1, (%rsi,%rcx,8)	/* store x[i] */
	incq	%rcx
	jmp	.Ltail

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
