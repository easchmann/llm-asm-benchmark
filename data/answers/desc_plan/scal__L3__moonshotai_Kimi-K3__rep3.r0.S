/* scal(long n, double a, double *x)
 *
 * Multiply every element of x by a, in place.
 *
 * System V AMD64 calling convention:
 *   rdi = n   (long)
 *   xmm0 = a  (double)
 *   rsi = x   (double *)
 *
 * Registers used (all caller-saved, no stack frame needed):
 *   rax = running element index i
 *   rcx = n4 = n & -4  (vector-loop bound, in elements)
 *   ymm1 = broadcast of a (low lane xmm1 is the scalar multiplier)
 *   ymm0, xmm2 = scratch
 */

	.text
	.globl	scal
	.type	scal, @function
scal:
	/* rcx = n rounded down to a multiple of 4 */
	movq	%rdi, %rcx
	andq	$-4, %rcx

	/* ymm1 = { a, a, a, a } (AVX broadcast; xmm0 preserved) */
	vbroadcastsd	%xmm0, %ymm1

	/* i = 0 */
	xorl	%eax, %eax

	/* ---- vector loop: 4 doubles (32 bytes) per iteration ---- */
.Lvec_test:
	cmpq	%rcx, %rax		/* i >= n4 ? */
	jae	.Ltail_test
	vmovupd	(%rsi,%rax,8), %ymm0	/* load x[i..i+3] (unaligned) */
	vmulpd	%ymm1, %ymm0, %ymm0	/* x[i..i+3] * a */
	vmovupd	%ymm0, (%rsi,%rax,8)	/* store back in place */
	addq	$4, %rax
	jmp	.Lvec_test

	/* ---- scalar remainder loop: 0..3 leftover elements ---- */
.Ltail_test:
	cmpq	%rdi, %rax		/* i >= n ? */
	jae	.Ldone
	vmovsd	(%rsi,%rax,8), %xmm2	/* load x[i] */
	vmulsd	%xmm1, %xmm2, %xmm2	/* x[i] * a (low lane of ymm1) */
	vmovsd	%xmm2, (%rsi,%rax,8)	/* store back in place */
	incq	%rax
	jmp	.Ltail_test

.Ldone:
	vzeroupper			/* avoid SSE/AVX transition penalty */
	ret
	.size	scal, .-scal

	.section .note.GNU-stack,"",@progbits
