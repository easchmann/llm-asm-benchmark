/* double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 ABI:  n in %rdi, x in %rsi, y in %rdx, result in %xmm0.
 *
 * Strategy: 4 independent 256-bit accumulators that process 16 doubles per
 * iteration (unrolled 4x4), then a 4-wide cleanup loop and a scalar tail for
 * the remaining < 4 elements.  No memory is accessed outside [x, x+8n) and
 * [y, y+8n), so any pointer alignment and any n >= 1 works.  Only caller-saved
 * registers are used.  No calls, no AVX-512.
 */

	.file	"dot.S"
	.text
	.globl	dot
	.type	dot, @function

dot:
	mov	%rdi, %rcx			/* rcx = remaining elements */

	vxorpd	%ymm0, %ymm0, %ymm0		/* accumulator 0 */
	vxorpd	%ymm1, %ymm1, %ymm1		/* accumulator 1 */
	vxorpd	%ymm2, %ymm2, %ymm2		/* accumulator 2 */
	vxorpd	%ymm3, %ymm3, %ymm3		/* accumulator 3 */

	cmp	$16, %rcx
	jb	.Ltail4

	.p2align 4
.Lloop16:
	vmovupd	(%rsi), %ymm4			/* load x[i .. i+3] */
	vmovupd	32(%rsi), %ymm5			/* load x[i+4 .. i+7] */
	vmovupd	64(%rsi), %ymm6			/* load x[i+8 .. i+11] */
	vmovupd	96(%rsi), %ymm7			/* load x[i+12 .. i+15] */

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
	vmovsd	(%rsi), %xmm4
	vmulsd	(%rdx), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm0, %xmm0

	add	$8, %rsi
	add	$8, %rdx
	dec	%rcx
	jnz	.Lloop1

.Lreduce:
	/* merge the four 4-lane accumulators, then sum the lanes */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vhaddpd	%xmm0, %xmm0, %xmm0	/* xmm0[0] = sum of all lanes */

	vzeroupper
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
