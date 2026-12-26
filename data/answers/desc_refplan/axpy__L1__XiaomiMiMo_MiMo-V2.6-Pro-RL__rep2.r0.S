/* axpy(n, a, x, y):
 *   for (i = 0; i < n; ++i) y[i] = a * x[i] + y[i];
 *
 * System V AMD64 ABI: n in %rdi, a in %xmm0, x in %rsi, y in %rdx.
 * AVX / AVX2 only (no AVX-512), no calls, no stack usage.
 */

	.text
	.globl	axpy
	.type	axpy, @function
	.p2align 4,,15
axpy:
	vbroadcastsd	%xmm0, %ymm0		/* ymm0 = a a a a  (%xmm0[0] still a) */
	movq	%rdi, %rax
	andq	$-4, %rax			/* rax = n & ~3 : end of vector part */
	xorl	%ecx, %ecx			/* i = 0 (rcx) */

	/* vector part: 4 doubles per iteration */
	.p2align 4
.Lvec:
	cmpq	%rax, %rcx
	jae	.Lscalar			/* i <= n-4 ? */
	vmovupd	(%rsi,%rcx,8), %ymm1		/* ymm1 = x[i..i+3] */
	vmulpd	%ymm0, %ymm1, %ymm1		/* ymm1 = a * x[i..i+3] */
	vaddpd	(%rdx,%rcx,8), %ymm1, %ymm1	/* + y[i..i+3] */
	vmovupd	%ymm1, (%rdx,%rcx,8)		/* store back */
	addq	$4, %rcx
	jmp	.Lvec

	/* scalar tail: handles n mod 4 leftovers (and all of n when n < 4) */
	.p2align 4
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	(%rdx,%rcx,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%rdx,%rcx,8)
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
