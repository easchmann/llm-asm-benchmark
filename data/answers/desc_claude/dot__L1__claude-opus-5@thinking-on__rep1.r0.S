/* call-id: 628158 */
/* double dot(long n, const double *x, const double *y)
 *   n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
 *
 * AVX implementation: 4 independent 256-bit accumulators over blocks of
 * 16 elements, then a 4-element loop, then a scalar remainder loop.
 */

	.text
	.globl	dot
	.type	dot, @function
dot:
	vxorpd		%xmm0, %xmm0, %xmm0	/* acc0 = 0 (also clears ymm0 high) */
	vxorpd		%xmm1, %xmm1, %xmm1	/* acc1 = 0 */
	vxorpd		%xmm2, %xmm2, %xmm2	/* acc2 = 0 */
	vxorpd		%xmm3, %xmm3, %xmm3	/* acc3 = 0 */

	movq		%rdi, %rcx		/* rcx = elements remaining */

	cmpq		$16, %rcx
	jl		.Lafter16

	.p2align 4
.Lloop16:
	vmovupd		  0(%rsi), %ymm4
	vmovupd		 32(%rsi), %ymm5
	vmovupd		 64(%rsi), %ymm6
	vmovupd		 96(%rsi), %ymm7

	vmulpd		  0(%rdx), %ymm4, %ymm4
	vmulpd		 32(%rdx), %ymm5, %ymm5
	vmulpd		 64(%rdx), %ymm6, %ymm6
	vmulpd		 96(%rdx), %ymm7, %ymm7

	vaddpd		%ymm4, %ymm0, %ymm0
	vaddpd		%ymm5, %ymm1, %ymm1
	vaddpd		%ymm6, %ymm2, %ymm2
	vaddpd		%ymm7, %ymm3, %ymm3

	addq		$128, %rsi
	addq		$128, %rdx
	subq		$16, %rcx
	cmpq		$16, %rcx
	jge		.Lloop16

.Lafter16:
	cmpq		$4, %rcx
	jl		.Lreduce

	.p2align 4
.Lloop4:
	vmovupd		(%rsi), %ymm4
	vmulpd		(%rdx), %ymm4, %ymm4
	vaddpd		%ymm4, %ymm0, %ymm0
	addq		$32, %rsi
	addq		$32, %rdx
	subq		$4, %rcx
	cmpq		$4, %rcx
	jge		.Lloop4

.Lreduce:
	vaddpd		%ymm1, %ymm0, %ymm0
	vaddpd		%ymm3, %ymm2, %ymm2
	vaddpd		%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd		%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0

	testq		%rcx, %rcx
	jz		.Ldone

	.p2align 4
.Lscalar:
	vmovsd		(%rsi), %xmm1
	vmulsd		(%rdx), %xmm1, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0
	addq		$8, %rsi
	addq		$8, %rdx
	decq		%rcx
	jnz		.Lscalar

.Ldone:
	vzeroupper
	ret

	.size	dot, .-dot
	.section	.note.GNU-stack,"",@progbits
