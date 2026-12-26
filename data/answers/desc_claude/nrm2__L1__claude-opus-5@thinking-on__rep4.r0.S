/* call-id: 271319 */
/* double nrm2(long n, const double *x)
 *   returns sqrt(sum_{i=0}^{n-1} x[i]*x[i])
 *
 * SysV: n -> %rdi, x -> %rsi, result -> %xmm0
 */

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* four vector accumulators */
	vxorpd		%xmm0, %xmm0, %xmm0
	vxorpd		%xmm1, %xmm1, %xmm1
	vxorpd		%xmm2, %xmm2, %xmm2
	vxorpd		%xmm3, %xmm3, %xmm3

	movq		%rdi, %rcx		/* remaining element count */

	cmpq		$16, %rcx
	jb		.Lblk4

	/* ---- main loop: 16 doubles (128 bytes) per iteration ---- */
	.p2align 4
.Lblk16:
	vmovupd		0(%rsi), %ymm4
	vmovupd		32(%rsi), %ymm5
	vmovupd		64(%rsi), %ymm6
	vmovupd		96(%rsi), %ymm7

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
	jae		.Lblk16

	/* ---- 4 doubles (32 bytes) per iteration ---- */
.Lblk4:
	cmpq		$4, %rcx
	jb		.Lreduce
	.p2align 4
.Lblk4loop:
	vmovupd		(%rsi), %ymm4
	vmulpd		%ymm4, %ymm4, %ymm4
	vaddpd		%ymm4, %ymm0, %ymm0
	addq		$32, %rsi
	subq		$4, %rcx
	cmpq		$4, %rcx
	jae		.Lblk4loop

	/* ---- horizontal reduction of the four accumulators ---- */
.Lreduce:
	vaddpd		%ymm1, %ymm0, %ymm0
	vaddpd		%ymm3, %ymm2, %ymm2
	vaddpd		%ymm2, %ymm0, %ymm0

	vextractf128	$1, %ymm0, %xmm1
	vaddpd		%xmm1, %xmm0, %xmm0		/* {a0+a2, a1+a3} */
	vunpckhpd	%xmm0, %xmm0, %xmm1		/* high half -> low */
	vaddsd		%xmm1, %xmm0, %xmm0		/* scalar total */

	/* ---- scalar tail (0..3 elements) ---- */
	testq		%rcx, %rcx
	jz		.Ldone
	.p2align 4
.Ltail:
	vmovsd		(%rsi), %xmm1
	vmulsd		%xmm1, %xmm1, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0
	addq		$8, %rsi
	decq		%rcx
	jnz		.Ltail

.Ldone:
	vsqrtsd		%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
