/* call-id: 629636 */
/*
 * double nrm2(long n, const double *x);
 *
 * returns sqrt(x[0]^2 + x[1]^2 + ... + x[n-1]^2)
 *
 * System V AMD64 ABI:  n -> %rdi,  x -> %rsi,  result -> %xmm0
 * Uses AVX only (no AVX-512), no external calls.
 */
	.text
	.p2align 4

	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* Defensive: n <= 0 -> 0.0 (the contract promises n >= 1). */
	testq	%rdi, %rdi
	jle	.Lnrm2_zero

	/* Zero accumulators:
	 *   %ymm0..%ymm3 : four running sums over the vectorized body
	 *   %xmm5        : running sum for the scalar tail              */
	vxorps	%ymm0, %ymm0, %ymm0
	vxorps	%ymm1, %ymm1, %ymm1
	vxorps	%ymm2, %ymm2, %ymm2
	vxorps	%ymm3, %ymm3, %ymm3
	vxorps	%xmm5, %xmm5, %xmm5

	movq	%rsi, %rdx		/* %rdx = x                      */
	movq	%rdi, %rcx
	shrq	$4, %rcx		/* %rcx = n / 16 (full blocks)   */
	movq	%rdi, %r8
	andq	$15, %r8		/* %r8 = n % 16 (tail count)     */

	testq	%rcx, %rcx
	je	.Lnrm2_tail

	/* Main loop: 16 doubles per iteration (4 ymm lanes), unaligned loads. */
.Lnrm2_vec:
	vmovupd	(%rdx), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rdx), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%rdx), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%rdx), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$128, %rdx
	subq	$1, %rcx
	jne	.Lnrm2_vec

.Lnrm2_tail:
	testq	%r8, %r8
	je	.Lnrm2_reduce

	/* Scalar loop over the remaining (n % 16) doubles. */
.Lnrm2_tloop:
	vmovsd	(%rdx), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm5, %xmm5
	addq	$8, %rdx
	subq	$1, %r8
	jne	.Lnrm2_tloop

.Lnrm2_reduce:
	/* Tree-reduce the four vector accumulators. */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0

	/* Horizontal sum across the ymm lanes. */
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vzeroupper
	vhaddpd	%xmm0, %xmm0, %xmm0	/* both lanes hold the body total */

	/* Add the tail partial sum and take the square root. */
	vaddsd	%xmm5, %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0
	ret

.Lnrm2_zero:
	vxorps	%xmm0, %xmm0, %xmm0
	ret

	.size	nrm2, .-nrm2

	.section .note.GNU-stack,"",@progbits
