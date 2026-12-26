/*
 * double nrm2(long n, const double *x)
 *
 * Returns sqrt( x[0]^2 + x[1]^2 + ... + x[n-1]^2 ).
 *
 * System V AMD64 ABI:  n in %rdi, x in %rsi, result in %xmm0.
 * Uses AVX (256-bit) packed doubles; unaligned loads (vmovupd) throughout,
 * so no alignment or end-guard is required. No calls, no stack frame.
 */

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/*
	 * Register layout:
	 *   %rdi : remaining byte count of the array (8*n), decremented as blocks
	 *          are consumed.  The loop tests are performed against it.
	 *   %rsi : running element pointer p; x[0 .. p) has been processed.
	 *   %ymm8..%ymm11 : 4 wide accumulators for the unrolled loop (16 elems/iter)
	 *   %ymm12        : accumulator for the 4-wide tail loop
	 *   %xmm4         : accumulator for the 0..3 scalar leftover elements
	 */

	shl	$3, %rdi			/* byte length = 8*n */

	/* Zero the four 256-bit accumulators. */
	vxorpd	%ymm8, %ymm8, %ymm8
	vxorpd	%ymm9, %ymm9, %ymm9
	vxorpd	%ymm10, %ymm10, %ymm10
	vxorpd	%ymm11, %ymm11, %ymm11

	/* ---------- Loop A: 16 doubles = 128 bytes per iteration ---------- */
.LloopA:
	cmp	$128, %rdi
	jl	.LendA
	vmovupd	(%rsi), %ymm0
	vmovupd	32(%rsi), %ymm1
	vmovupd	64(%rsi), %ymm2
	vmovupd	96(%rsi), %ymm3

	vmulpd	%ymm0, %ymm0, %ymm0
	vmulpd	%ymm1, %ymm1, %ymm1
	vmulpd	%ymm2, %ymm2, %ymm2
	vmulpd	%ymm3, %ymm3, %ymm3

	vaddpd	%ymm0, %ymm8, %ymm8
	vaddpd	%ymm1, %ymm9, %ymm9
	vaddpd	%ymm2, %ymm10, %ymm10
	vaddpd	%ymm3, %ymm11, %ymm11

	add	$128, %rsi
	sub	$128, %rdi
	jmp	.LloopA
.LendA:

	/* ---------- Loop B: 4 doubles = 32 bytes per iteration ---------- */
	vxorpd	%ymm12, %ymm12, %ymm12
.LloopB:
	cmp	$32, %rdi
	jl	.LendB
	vmovupd	(%rsi), %ymm0
	vmulpd	%ymm0, %ymm0, %ymm0
	vaddpd	%ymm0, %ymm12, %ymm12
	add	$32, %rsi
	sub	$32, %rdi
	jmp	.LloopB
.LendB:

	/* ---------- Loop C: scalar tail, 0..3 elements = 0..24 bytes ---------- */
	vxorpd	%xmm4, %xmm4, %xmm4
.LloopC:
	test	%rdi, %rdi
	jle	.LendC
	vmovsd	(%rsi), %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm4, %xmm4
	add	$8, %rsi
	sub	$8, %rdi
	jmp	.LloopC
.LendC:

	/* ---------- Reduction of the vector accumulators ---------- */
	vaddpd	%ymm8, %ymm9, %ymm5		/* ymm5 = ymm8 + ymm9        */
	vaddpd	%ymm10, %ymm11, %ymm6		/* ymm6 = ymm10 + ymm11      */
	vaddpd	%ymm5, %ymm6, %ymm5		/* ymm5 = ymm5 + ymm6        */
	vaddpd	%ymm5, %ymm12, %ymm5		/* ymm5 = ymm5 + ymm12       */

	/* Horizontal add of the 4 doubles in %ymm5. */
	vextractf128	$1, %ymm5, %xmm6	/* xmm6 = high 128 bits      */
	vaddpd	%xmm5, %xmm6, %xmm5		/* (a0+a2, a1+a3, -, -)      */
	vunpckhpd %xmm5, %xmm5, %xmm7		/* xmm7[0] = a1+a3           */
	vaddsd	%xmm5, %xmm7, %xmm0		/* xmm0[0] = a0+a2+a1+a3     */

	/* Add the scalar tail sum and take the square root. */
	vaddsd	%xmm4, %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0

	vzeroupper
	ret

	.size	nrm2, .-nrm2
