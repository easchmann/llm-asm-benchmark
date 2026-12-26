/* scal(long n, double a, double *x)
 *
 *	void scal(long n, double a, double *x) {
 *	    for (long i = 0; i < n; i++)
 *		x[i] = a * x[i];
 *	}
 *
 * System V AMD64 calling convention:
 *	n = rdi, a = xmm0 (low 64 bits), x = rsi
 *
 * Strategy: AVX2 main loop, 8 doubles (2 YMM registers, 64 bytes) per
 * iteration.  The low 3 bits of n drive a bitmask cleanup performing at
 * most one 4-double (256-bit) step, one 2-double (128-bit) step and one
 * 1-double (scalar) step, covering n mod 8 elements exactly once each.
 *
 * Only caller-saved registers are used; no stack frame is needed.
 * No AVX-512.  Calls nothing.
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	vbroadcastsd	%xmm0, %ymm0	/* ymm0 = [a, a, a, a]; also sets xmm0 = [a, a] */

	movq	%rdi, %r8
	andq	$-8, %r8		/* r8 = n & ~7 (elements done by main loop) */
	leaq	(%rsi,%r8,8), %rdx	/* rdx = x + (n & ~7): main-loop end pointer */
	movq	%rsi, %rax		/* rax = cursor */

	cmpq	%rdx, %rax
	jae	.Lcleanup		/* n < 8: skip main loop */

	/* Main loop: 8 doubles (64 bytes) per iteration */
.Lloop:
	vmovupd	(%rax), %ymm1		/* elements i..i+3   */
	vmovupd	32(%rax), %ymm2		/* elements i+4..i+7 */
	vmulpd	%ymm0, %ymm1, %ymm1
	vmulpd	%ymm0, %ymm2, %ymm2
	vmovupd	%ymm1, (%rax)
	vmovupd	%ymm2, 32(%rax)
	addq	$64, %rax
	cmpq	%rdx, %rax
	jb	.Lloop

	/* Cleanup: remaining n & 7 elements, selected by low bits of n */
.Lcleanup:
	testl	$4, %edi		/* 4 more elements? */
	je	.Ltail2
	vmovupd	(%rax), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	%ymm1, (%rax)
	addq	$32, %rax
.Ltail2:
	testl	$2, %edi		/* 2 more elements? */
	je	.Ltail1
	vmovupd	(%rax), %xmm1		/* xmm0 = [a, a] here */
	vmulpd	%xmm0, %xmm1, %xmm1
	vmovupd	%xmm1, (%rax)
	addq	$16, %rax
.Ltail1:
	testl	$1, %edi		/* 1 more element? */
	je	.Ldone
	vmovsd	(%rax), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%rax)
.Ldone:
	vzeroupper			/* avoid AVX/SSE transition penalty for caller */
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
