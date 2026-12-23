/* void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 ABI:
 *   n  -> %rdi          (long)
 *   a  -> %xmm0         (double)
 *   x  -> %rsi          (const double *)
 *   y  -> %rdx          (double *)
 *
 * Computes: y[i] = a * x[i] + y[i], for i = 0 .. n-1.
 * Uses AVX (4 doubles per iteration) plus a scalar tail.
 */

	.text
	.globl	axpy
	.type	axpy, @function

axpy:
	/* Broadcast a from the low lane of %xmm0 to all 4 lanes of %ymm0. */
	vunpcklpd	%xmm0, %xmm0, %xmm0	/* xmm0 = [a, a]          */
	vinsertf128	$1, %xmm0, %ymm0, %ymm0	/* ymm0 = [a, a, a, a]    */

	movq	%rdi, %rcx
	shrq	$2, %rcx			/* rcx = n / 4 */
	je	.Ltail_check

	.p2align 4
.Lvec_loop:
	vmovupd	(%rsi), %ymm1			/* load 4 x values        */
	vmulpd	%ymm0, %ymm1, %ymm1		/* ymm1 = a * x           */
	vaddpd	(%rdx), %ymm1, %ymm1		/* ymm1 += y (mem op is   */
						/* unaligned-safe in AVX) */
	vmovupd	%ymm1, (%rdx)			/* store 4 y values       */
	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jne	.Lvec_loop

.Ltail_check:
	andq	$3, %rdi			/* rdi = n % 4 */
	je	.Ldone

	.p2align 4
.Lscalar_loop:
	vmovsd	(%rsi), %xmm1			/* load one x value       */
	vmulsd	%xmm0, %xmm1, %xmm1		/* xmm1 = a * x           */
	vaddsd	(%rdx), %xmm1, %xmm1		/* xmm1 += y              */
	vmovsd	%xmm1, (%rdx)			/* store one y value      */
	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rdi
	jne	.Lscalar_loop

.Ldone:
	vzeroupper
	ret

	.size	axpy, .-axpy
	.section	.note.GNU-stack,"",@progbits
