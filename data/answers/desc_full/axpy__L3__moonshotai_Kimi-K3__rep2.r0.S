/* void axpy(long n, double a, const double *x, double *y)
 *
 * System V AMD64 calling convention:
 *   rdi  = n
 *   xmm0 = a
 *   rsi  = x
 *   rdx  = y
 *
 * Computes y[i] += a * x[i] for i = 0 .. n-1 (y updated in place).
 * Uses AVX for 4 doubles per iteration, scalar SSE (VEX-encoded)
 * for the remainder. Only caller-saved registers are clobbered.
 */
	.text
	.globl	axpy
	.type	axpy, @function
axpy:
	vbroadcastsd	%xmm0, %ymm1		/* ymm1 = (a, a, a, a) */

	xorl	%eax, %eax			/* i = 0 */
	movq	%rdi, %rcx
	shrq	$2, %rcx			/* rcx = n / 4 (vector blocks) */
	je	.Ltail_check

	.p2align 4
.Lloop4:
	vmovupd	(%rsi,%rax,8), %ymm2		/* ymm2 = x[i..i+3]          */
	vmulpd	%ymm1, %ymm2, %ymm2		/* ymm2 = a * x[i..i+3]      */
	vaddpd	(%rdx,%rax,8), %ymm2, %ymm2	/* ymm2 += y[i..i+3]         */
	vmovupd	%ymm2, (%rdx,%rax,8)		/* y[i..i+3] = ymm2          */
	addq	$4, %rax
	subq	$1, %rcx
	jne	.Lloop4

.Ltail_check:
	andl	$3, %edi			/* remaining elements: n % 4 */
	je	.Ldone

	.p2align 4
.Ltail:
	vmovsd	(%rsi,%rax,8), %xmm2		/* xmm2 = x[i]      */
	vmulsd	%xmm0, %xmm2, %xmm2		/* xmm2 = a * x[i]  */
	vaddsd	(%rdx,%rax,8), %xmm2, %xmm2	/* xmm2 += y[i]     */
	vmovsd	%xmm2, (%rdx,%rax,8)		/* y[i] = xmm2      */
	addq	$1, %rax
	subl	$1, %edi
	jne	.Ltail

.Ldone:
	vzeroupper				/* clear upper YMM state */
	ret
	.size	axpy, .-axpy

	.section	.note.GNU-stack,"",@progbits
