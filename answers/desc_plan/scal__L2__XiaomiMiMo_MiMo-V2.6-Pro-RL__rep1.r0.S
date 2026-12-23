/* scal.S
 * void scal(long n, double a, double *x)
 *
 * System V AMD64 ABI:
 *   n  -> %rdi  (integer arg 1)
 *   a  -> %xmm0 (SSE arg 1, lane 0 valid)
 *   x  -> %rsi  (integer arg 2)
 *
 * Computes x[i] = a * x[i] for i = 0 .. n-1, in place.
 * Uses AVX (256-bit packed double) for the bulk, with a 128-bit and a
 * scalar tail.  Only unaligned moves, no calls, no stack usage, no
 * callee-saved registers touched.
 */

	.file	"scal.S"
	.text
	.p2align 4
	.globl	scal
	.type	scal, @function
scal:
	.cfi_startproc

	/* Defensive guard (spec guarantees n >= 1). */
	testq	%rdi, %rdi
	jle	.Lexit

	/* Broadcast a into all four double lanes of ymm0.
	 * xmm0 becomes [a,a], which is exactly the constant needed by the
	 * 128-bit tail; ymm0 becomes [a,a,a,a].
	 * (Pure AVX: vunpcklpd + vinsertf128, equivalent to
	 *  vbroadcastsd %xmm0, %ymm0.)
	 */
	vunpcklpd	%xmm0, %xmm0, %xmm0
	vinsertf128	$1, %xmm0, %ymm0, %ymm0

	/* q   = n >> 2   -> %rcx   (full 256-bit blocks)
	 * rem = n & 3    -> %edx   (0..3 leftover elements)
	 */
	movq	%rdi, %rcx
	shrq	$2, %rcx
	movl	%edi, %edx
	andl	$3, %edx

	testq	%rcx, %rcx
	je	.Ltail2

	.p2align 4
.Lloop:
	vmovupd	(%rsi), %ymm1		/* load 4 doubles (unaligned) */
	vmulpd	%ymm0, %ymm1, %ymm1	/* * a */
	vmovupd	%ymm1, (%rsi)		/* store back */
	addq	$32, %rsi
	decq	%rcx
	jnz	.Lloop

.Ltail2:
	testl	$2, %edx		/* rem >= 2 ? */
	je	.Ltail1
	vmovupd	(%rsi), %xmm1		/* load 2 doubles */
	vmulpd	%xmm0, %xmm1, %xmm1	/* * [a,a] */
	vmovupd	%xmm1, (%rsi)
	addq	$16, %rsi

.Ltail1:
	testl	$1, %edx		/* rem odd ? */
	je	.Lexit
	vmovsd	(%rsi), %xmm1		/* load 1 double */
	vmulsd	%xmm0, %xmm1, %xmm1	/* * a */
	vmovsd	%xmm1, (%rsi)

.Lexit:
	vzeroupper
	ret

	.size	scal, .-scal
	.cfi_endproc

	.section	.note.GNU-stack,"",@progbits
