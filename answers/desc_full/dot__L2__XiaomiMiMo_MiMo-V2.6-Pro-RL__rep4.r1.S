/* double dot(long n, const double *x, const double *y);
 *
 * System V AMD64 ABI:  n in %rdi, x in %rsi, y in %rdx, result in %xmm0.
 *
 * Strategy: four independent 256-bit accumulators processing 16 doubles per
 * iteration, then a 4-wide cleanup loop and a scalar tail for the remaining
 * < 4 elements.  All memory accesses stay inside [x, x+8n) and [y, y+8n), so
 * any pointer alignment and any n >= 1 is safe.  Only caller-saved registers
 * are used.  No calls, no AVX-512.
 *
 * IMPORTANT: a VEX-encoded 128-bit instruction (e.g. vaddsd %xmm.., %xmm0,
 * %xmm0) zeroes bits [255:128] of the destination YMM register.  Therefore the
 * scalar tail MUST NOT accumulate into %ymm0..%ymm3; it uses its own register
 * %xmm8, which is added to the result at the very end.
 */

	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function

dot:
	mov	%rdi, %rcx			/* rcx = elements remaining */

	vxorpd	%xmm8, %xmm8, %xmm8		/* scalar tail accumulator (separate!) */
	vxorpd	%ymm0, %ymm0, %ymm0		/* 256-bit accumulator 0 */
	vxorpd	%ymm1, %ymm1, %ymm1		/* 256-bit accumulator 1 */
	vxorpd	%ymm2, %ymm2, %ymm2		/* 256-bit accumulator 2 */
	vxorpd	%ymm3, %ymm3, %ymm3		/* 256-bit accumulator 3 */

	cmp	$16, %rcx
	jb	.Ltail4

	.p2align 4
.Lloop16:
	vmovupd	(%rsi), %ymm4			/* x[i .. i+3]   */
	vmovupd	32(%rsi), %ymm5			/* x[i+4 .. i+7] */
	vmovupd	64(%rsi), %ymm6			/* x[i+8 .. i+11] */
	vmovupd	96(%rsi), %ymm7			/* x[i+12 .. i+15] */

	vmulpd	(%rdx), %ymm4, %ymm4
	vmulpd	32(%rdx), %ymm5, %ymm5
	vmulpd	64(%rdx), %ymm6, %ymm6
	vmulpd	96(%rdx), %ymm7, %ymm7

	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3

	add	$128, %rsi
	add	$128, %rdx
	sub	$16, %rcx
	cmp	$16, %rcx
	jae	.Lloop16

.Ltail4:
	cmp	$4, %rcx
	jb	.Ltail1

	.p2align 4
.Lloop4:
	vmovupd	(%rsi), %ymm4
	vmulpd	(%rdx), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	add	$32, %rsi
	add	$32, %rdx
	sub	$4, %rcx
	cmp	$4, %rcx
	jae	.Lloop4

.Ltail1:
	test	%rcx, %rcx
	jz	.Lreduce

	.p2align 4
.Lloop1:
	vmovsd	(%rsi), %xmm4			/* leaves ymm0..ymm3 alone */
	vmulsd	(%rdx), %xmm4, %xmm4
	addsd	%xmm4, %xmm8			/* legacy SSE add: no ymm zeroing */

	add	$8, %rsi
	add	$8, %rdx
	dec	%rcx
	jnz	.Lloop1

.Lreduce:
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0		/* ymm0 = all four accumulators */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		/* xmm0[0] = a0+a2, xmm0[1] = a1+a3 */
	vhaddpd	%xmm0, %xmm0, %xmm0		/* xmm0[0] = sum over all lanes */
	addsd	%xmm8, %xmm0			/* add the scalar tail */

	vzeroupper
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
