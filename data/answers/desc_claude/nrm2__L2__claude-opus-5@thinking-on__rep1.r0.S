/* call-id: 446889 */
/* double nrm2(long n, const double *x)
 *   returns sqrt(sum_i x[i]^2)
 *   n  -> %rdi
 *   x  -> %rsi
 *   result -> %xmm0
 */

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* zero the four accumulators */
	vxorpd		%xmm0, %xmm0, %xmm0
	vxorpd		%xmm1, %xmm1, %xmm1
	vxorpd		%xmm2, %xmm2, %xmm2
	vxorpd		%xmm3, %xmm3, %xmm3

	xorl		%ecx, %ecx		/* i = 0 */

	/* ---- main loop: 16 doubles per iteration ---- */
	movq		%rdi, %rdx
	andq		$-16, %rdx		/* rdx = n & ~15 */
	testq		%rdx, %rdx
	je		.L2
.L1:
	vmovupd		  (%rsi,%rcx,8), %ymm4
	vmovupd		32(%rsi,%rcx,8), %ymm5
	vmovupd		64(%rsi,%rcx,8), %ymm6
	vmovupd		96(%rsi,%rcx,8), %ymm7
	vmulpd		%ymm4, %ymm4, %ymm4
	vmulpd		%ymm5, %ymm5, %ymm5
	vmulpd		%ymm6, %ymm6, %ymm6
	vmulpd		%ymm7, %ymm7, %ymm7
	vaddpd		%ymm4, %ymm0, %ymm0
	vaddpd		%ymm5, %ymm1, %ymm1
	vaddpd		%ymm6, %ymm2, %ymm2
	vaddpd		%ymm7, %ymm3, %ymm3
	addq		$16, %rcx
	cmpq		%rdx, %rcx
	jb		.L1
.L2:
	/* ---- 4 doubles per iteration ---- */
	movq		%rdi, %rdx
	andq		$-4, %rdx		/* rdx = n & ~3 */
	cmpq		%rdx, %rcx
	jae		.L4
.L3:
	vmovupd		(%rsi,%rcx,8), %ymm4
	vmulpd		%ymm4, %ymm4, %ymm4
	vaddpd		%ymm4, %ymm0, %ymm0
	addq		$4, %rcx
	cmpq		%rdx, %rcx
	jb		.L3
.L4:
	/* ---- horizontal reduction of the accumulators ---- */
	vaddpd		%ymm1, %ymm0, %ymm0
	vaddpd		%ymm3, %ymm2, %ymm2
	vaddpd		%ymm2, %ymm0, %ymm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd		%xmm1, %xmm0, %xmm0
	vhaddpd		%xmm0, %xmm0, %xmm0	/* xmm0[0] = partial sum */

	/* ---- scalar tail (0..3 elements) ---- */
	cmpq		%rdi, %rcx
	jae		.L6
.L5:
	vmovsd		(%rsi,%rcx,8), %xmm1
	vmulsd		%xmm1, %xmm1, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0
	incq		%rcx
	cmpq		%rdi, %rcx
	jb		.L5
.L6:
	vsqrtsd		%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
