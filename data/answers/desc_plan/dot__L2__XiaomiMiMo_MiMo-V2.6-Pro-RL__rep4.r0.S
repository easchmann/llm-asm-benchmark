/*
 * double dot(long n, const double *x, const double *y);
 *
 * Computes sum_{i=0}^{n-1} x[i] * y[i] using AVX (256-bit) vectors,
 * with logical peeling of the tail by powers of two:
 *   16-element blocks (main loop, 4 accumulators, unrolled x4),
 *    4-element blocks,
 *    2-element tail (128-bit load),
 *    1-element tail (scalar load).
 * Every element of the arrays is read exactly once and nothing is read
 * outside [0, n), so the code is safe at page boundaries.
 *
 * System V AMD64 ABI: n in rdi, x in rsi, y in rdx, result in xmm0.
 * No callee-saved registers are touched, no stack, no calls.
 */

	.text
	.globl dot
	.type dot,@function
dot:
	/* ---- counts ---------------------------------------------------
	 * rax = q = n >>> 4            (16-element blocks)
	 * rcx = k = (n >>> 2) & 3      (4-element blocks, 0..3)
	 * r8d = m = n & 3              (tail flags: bit1 = 2 elems, bit0 = 1 elem)
	 */
	movq	%rdi, %rax
	shrq	$4, %rax
	movq	%rdi, %rcx
	shrq	$2, %rcx
	andl	$3, %ecx
	movl	%edi, %r8d
	andl	$3, %r8d

	/* ---- zero the accumulators ---------------------------------- */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%xmm5, %xmm5, %xmm5		/* tail accumulator */

	/* ==== BLOCK A: 16 elements per iteration ===================== */
	testq	%rax, %rax
	jz	.LskipA
	.p2align 4
.LloopA:
	vmovupd	(%rsi), %ymm6
	vmovupd	(%rdx), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm0, %ymm0

	vmovupd	32(%rsi), %ymm6
	vmovupd	32(%rdx), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm1, %ymm1

	vmovupd	64(%rsi), %ymm6
	vmovupd	64(%rdx), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	vmovupd	96(%rsi), %ymm6
	vmovupd	96(%rdx), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm3, %ymm3

	addq	$128, %rsi
	addq	$128, %rdx
	decq	%rax
	jnz	.LloopA
.LskipA:

	/* ==== BLOCK B: 4 elements per iteration ====================== */
	testq	%rcx, %rcx
	jz	.LskipB
	.p2align 4
.LloopB:
	vmovupd	(%rsi), %ymm6
	vmovupd	(%rdx), %ymm7
	vmulpd	%ymm7, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm4, %ymm4

	addq	$32, %rsi
	addq	$32, %rdx
	decq	%rcx
	jnz	.LloopB
.LskipB:

	/* ==== BLOCK C: 2-element tail, only if (n & 2) != 0 =========== */
	testb	$2, %r8b
	jz	.LskipC
	vmovupd	(%rsi), %xmm6
	vmovupd	(%rdx), %xmm7
	vmulpd	%xmm7, %xmm6, %xmm6
	vaddpd	%xmm6, %xmm5, %xmm5
	leaq	16(%rsi), %rsi
	leaq	16(%rdx), %rdx
.LskipC:

	/* ==== BLOCK D: 1-element tail, only if (n & 1) != 0 =========== */
	testb	$1, %r8b
	jz	.LskipD
	vmovsd	(%rsi), %xmm6
	vmovsd	(%rdx), %xmm7
	vmulsd	%xmm7, %xmm6, %xmm6
	/* vaddsd preserves bits 64..127 of the first source, so the
	 * 2-element tail sum in lane 1 of xmm5 survives.               */
	vaddsd	%xmm6, %xmm5, %xmm5
.LskipD:

	/* ==== final reduction ======================================== */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm2, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm0, %ymm0
	vaddpd	%ymm4, %ymm0, %ymm0

	vextractf128	$1, %ymm0, %xmm6
	vaddpd	%xmm6, %xmm0, %xmm0		/* 128-bit pair sums */
	vaddpd	%xmm5, %xmm0, %xmm0		/* add the tail sums */
	vhaddpd	%xmm0, %xmm0, %xmm0		/* total in both lanes */

	vzeroupper
	ret
	.size dot, .-dot

	.section .note.GNU-stack,"",@progbits
