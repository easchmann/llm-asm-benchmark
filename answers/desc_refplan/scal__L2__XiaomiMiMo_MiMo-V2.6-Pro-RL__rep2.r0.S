/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64 ABI: n in rdi, a in xmm0, x in rsi.
 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
 *
 * Uses AVX (256-bit) for the main loop and VEX scalar SSE2 for the tail.
 */

	.text
	.globl	scal
	.type	scal, @function
	.p2align	4
scal:
	xorl	%ecx, %ecx		/* i = 0 */
	movq	%rdi, %rax
	andq	$-4, %rax		/* end of vectorized part: n & ~3 */
	vbroadcastsd	%xmm0, %ymm0	/* ymm0 = [a a a a] (xmm0 lane 0 = a) */

	.p2align	4
.Lvec:
	cmpq	%rax, %rcx
	jge	.Lscalar
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rsi,%rcx,8)
	addq	$4, %rcx
	jmp	.Lvec

	.p2align	4
.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rsi,%rcx,8)
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
