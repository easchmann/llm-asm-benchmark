/*
 * scal(long n, double a, double *x)
 *
 * System V AMD64:  n in %rdi, a in %xmm0, x in %rsi.
 * Computes x[i] *= a for i = 0 .. n-1, in place.
 *
 * Regions (disjoint, covering exactly n elements):
 *   1) AVX2 loop : 8 doubles / iteration   (n & ~7 elements)
 *   2) AVX block : 4 doubles               (if n & 7 >= 4)
 *   3) SSE tail  : 2 doubles + / or 1 double (n mod 4 elements)
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	/* --- setup: split n into n8 = n & ~7 and t = n & 7 --- */
	movq	%rdi, %r8
	andq	$7, %r8			/* r8 = t  = n & 7, tail count      */
	andq	$-8, %rdi		/* rdi = n8 = n & ~7                */
	leaq	(%rsi,%rdi,8), %rdx	/* rdx = end of 8-wide region (p end) */

	vbroadcastsd %xmm0, %ymm1	/* ymm1 = [a a a a]; xmm1 = [a a]  */

	/* --- main loop: 8 doubles (64 bytes) per iteration --- */
	cmpq	%rdx, %rsi		/* entry guard: n < 8 -> skip loop */
	jae	.Ltail
.Lloop:
	vmulpd	(%rsi), %ymm1, %ymm2	/* elements 8j .. 8j+3 */
	vmulpd	32(%rsi), %ymm1, %ymm3	/* elements 8j+4 .. 8j+7 */
	vmovupd	%ymm2, (%rsi)
	vmovupd	%ymm3, 32(%rsi)
	addq	$64, %rsi
	cmpq	%rdx, %rsi
	jb	.Lloop

	/* --- optional 4-wide block (n & 7 >= 4) --- */
.Ltail:
	cmpq	$4, %r8
	jb	.Ltail2
	vmulpd	(%rsi), %ymm1, %ymm2
	vmovupd	%ymm2, (%rsi)
	addq	$32, %rsi
	subq	$4, %r8

	/* --- 2-wide tail (n mod 4 >= 2) --- */
.Ltail2:
	cmpq	$2, %r8
	jb	.Ltail1
	vmulpd	(%rsi), %xmm1, %xmm2	/* xmm1 holds [a a] */
	vmovupd	%xmm2, (%rsi)
	addq	$16, %rsi
	subq	$2, %r8

	/* --- scalar tail (n mod 4 == 1) --- */
.Ltail1:
	testq	%r8, %r8
	jz	.Ldone
	vmulsd	(%rsi), %xmm0, %xmm2
	vmovsd	%xmm2, (%rsi)

.Ldone:
	vzeroupper
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
