/* void scal(long n, double a, double *x)
 *
 * Computes x = a * x in place.
 *
 * System V AMD64 convention:
 *   rdi  = n
 *   xmm0 = a
 *   rsi  = x
 */
	.text
	.globl	scal
	.type	scal, @function
scal:
	vbroadcastsd	%xmm0, %ymm1		/* ymm1 = [a, a, a, a] */

	movq	%rdi, %rax
	shrq	$2, %rdi			/* rdi = n / 4  (vector iters) */
	andq	$3, %rax			/* rax = n % 4  (tail count) */

	testq	%rdi, %rdi
	je	2f

	/* Main loop: 4 doubles per iteration (unaligned access is fine) */
	.p2align	4
1:
	vmovupd	(%rsi), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%rsi)
	addq	$32, %rsi
	subq	$1, %rdi
	jne	1b

2:
	testq	%rax, %rax
	je	4f

	/* Tail loop: one double per iteration */
3:
	vmulsd	(%rsi), %xmm0, %xmm2
	vmovsd	%xmm2, (%rsi)
	addq	$8, %rsi
	subq	$1, %rax
	jne	3b

4:
	vzeroupper
	ret
	.size	scal, .-scal

	.section	.note.GNU-stack,"",@progbits
