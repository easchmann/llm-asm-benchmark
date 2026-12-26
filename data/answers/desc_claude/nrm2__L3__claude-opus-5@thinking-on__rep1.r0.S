/* call-id: 653411 */
/* double nrm2(long n, const double *x)
 *   n  -> %rdi
 *   x  -> %rsi
 *   result -> %xmm0
 *
 * Computes sqrt(sum_{i=0}^{n-1} x[i]*x[i]) using AVX, with four
 * independent accumulators and a 16-element unrolled main loop.
 */

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* zero the four accumulators (zeroing the xmm part clears ymm) */
	vxorpd		%xmm0, %xmm0, %xmm0
	vxorpd		%xmm1, %xmm1, %xmm1
	vxorpd		%xmm2, %xmm2, %xmm2
	vxorpd		%xmm3, %xmm3, %xmm3

	movq		%rdi, %rcx		/* rcx = remaining elements */

	cmpq		$16, %rcx
	jb		.Lcheck4

	.p2align 4
.Lloop16:
	vmovupd		  0(%rsi), %ymm4
	vmovupd		 32(%rsi), %ymm5
	vmovupd		 64(%rsi), %ymm6
	vmovupd		 96(%rsi), %ymm7

	vmulpd		%ymm4, %ymm4, %ymm4
	vmulpd		%ymm5, %ymm5, %ymm5
	vmulpd		%ymm6, %ymm6, %ymm6
	vmulpd		%ymm7, %ymm7, %ymm7

	vaddpd		%ymm4, %ymm0, %ymm0
	vaddpd		%ymm5, %ymm1, %ymm1
	vaddpd		%ymm6, %ymm2, %ymm2
	vaddpd		%ymm7, %ymm3, %ymm3

	addq		$128, %rsi
	subq		$16, %rcx
	cmpq		$16, %rcx
	jae		.Lloop16

.Lcheck4:
	cmpq		$4, %rcx
	jb		.Lreduce

	.p2align 4
.Lloop4:
	vmovupd		(%rsi), %ymm4
	vmulpd		%ymm4, %ymm4, %ymm4
	vaddpd		%ymm4, %ymm0, %ymm0
	addq		$32, %rsi
	subq		$4, %rcx
	cmpq		$4, %rcx
	jae		.Lloop4

.Lreduce:
	/* fold the four 256-bit accumulators into one */
	vaddpd		%ymm1, %ymm0, %ymm0
	vaddpd		%ymm3, %ymm2, %ymm2
	vaddpd		%ymm2, %ymm0, %ymm0

	/* horizontal sum of ymm0 into xmm0[0] */
	vextractf128	$1, %ymm0, %xmm1
	vaddpd		%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0

	/* scalar tail: 0..3 remaining elements */
	testq		%rcx, %rcx
	je		.Ldone

	.p2align 4
.Lloop1:
	vmovsd		(%rsi), %xmm4
	vmulsd		%xmm4, %xmm4, %xmm4
	vaddsd		%xmm4, %xmm0, %xmm0
	addq		$8, %rsi
	decq		%rcx
	jne		.Lloop1

.Ldone:
	vsqrtsd		%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
