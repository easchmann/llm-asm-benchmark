/*
 * void scal(long n, double a, double *x);
 *
 * System V AMD64: n in rdi, a in xmm0, x in rsi.
 * Computes x[i] = a * x[i] for i in [0, n-1], in place.
 *
 * GNU assembler, AT&T syntax; uses AVX / AVX2 (no AVX-512).
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	/* rdi = n, rsi = x, xmm0 = a (only low 64 bits are defined) */

	vpermpd	$0, %ymm0, %ymm0		/* ymm0 = [a, a, a, a]; low lane still a */

	movq	%rdi, %rax
	andq	$-4, %rax			/* rax = n & ~3  (vectorized length) */

	xorl	%ecx, %ecx			/* i = 0 */
	testq	%rax, %rax
	je	.Lscalar			/* n < 4 -> no vector work */

	.p2align 4
.Lvector:
	vmovupd	(%rsi,%rcx,8), %ymm1		/* ymm1 = x[i..i+3] */
	vmulpd	%ymm0, %ymm1, %ymm1		/* ymm1 *= a */
	vmovupd	%ymm1, (%rsi,%rcx,8)		/* x[i..i+3] = ymm1 */
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvector

.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone				/* nothing left to do */
	.p2align 4
.Ltail:
	vmulsd	(%rsi,%rcx,8), %xmm0, %xmm1	/* xmm1 = a * x[i] */
	vmovsd	%xmm1, (%rsi,%rcx,8)		/* x[i] = xmm1 */
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Ltail

.Ldone:
	vzeroupper
	ret

	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
