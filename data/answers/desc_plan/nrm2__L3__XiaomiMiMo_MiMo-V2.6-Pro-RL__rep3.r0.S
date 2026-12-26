/*
 * double nrm2(long n, const double *x);
 *
 * Returns sqrt( x[0]^2 + x[1]^2 + ... + x[n-1]^2 ).
 *
 * System V AMD64 ABI:  n -> rdi, x -> rsi, result -> xmm0 (low 64 bits).
 * Uses AVX/AVX2 (256-bit packed doubles) plus a small 128-bit / scalar tail.
 * No calls, no callee-saved registers, no stack frame.
 */

	.text
	.p2align 4
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/*
	 * Byte-address bounds (all derived from n; n >= 1 normally):
	 *   r8  = end16 = x + 8*(n & ~15)   end of the 16-element (4*ymm) loop
	 *   r9  = end4  = x + 8*(n & ~3)    end of the 4-element (1*ymm) loop
	 *   r10 = end2  = x + 8*(n & ~1)    end of the 2-element (1*xmm) loop
	 *   r11 = endN  = x + 8*n           one past the last element
	 *   rax = running pointer p, starts at x
	 */
	movq	%rdi, %rcx
	andq	$-16, %rcx			/* n & ~15 */
	leaq	(%rsi,%rcx,8), %r8		/* end16  */
	movq	%rdi, %rcx
	andq	$-4, %rcx			/* n & ~3 */
	leaq	(%rsi,%rcx,8), %r9		/* end4   */
	movq	%rdi, %rcx
	andq	$-2, %rcx			/* n & ~1 */
	leaq	(%rsi,%rcx,8), %r10		/* end2   */
	leaq	(%rsi,%rdi,8), %r11		/* endN   */
	movq	%rsi, %rax			/* p = x  */

	/* accumulators: ymm0..ymm3 lane-wise sums of squares */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3
	/* separate accumulator for the 128-bit/scalar tail (see note below) */
	vxorpd	%xmm8, %xmm8, %xmm8

	/*
	 * Main loop: 16 elements (128 bytes) per iteration, 4 unaligned
	 * ymm loads, 4 independent accumulation chains.
	 */
	.p2align 4
.Lloop16:
	cmpq	%rax, %r8			/* r8 - p ; end16 <= p -> done */
	jbe	.Lloop16_done
	vmovupd	(%rax), %ymm4
	vmovupd	32(%rax), %ymm5
	vmovupd	64(%rax), %ymm6
	vmovupd	96(%rax), %ymm7
	vmulpd	%ymm4, %ymm4, %ymm4
	vmulpd	%ymm5, %ymm5, %ymm5
	vmulpd	%ymm6, %ymm6, %ymm6
	vmulpd	%ymm7, %ymm7, %ymm7
	vaddpd	%ymm4, %ymm0, %ymm0
	vaddpd	%ymm5, %ymm1, %ymm1
	vaddpd	%ymm6, %ymm2, %ymm2
	vaddpd	%ymm7, %ymm3, %ymm3
	addq	$128, %rax
	jmp	.Lloop16
.Lloop16_done:

	/*
	 * 4-element leftover loop: one ymm (32 bytes) per iteration.
	 */
.Lloop4:
	cmpq	%rax, %r9			/* end4 <= p -> done */
	jbe	.Lloop4_done
	vmovupd	(%rax), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0
	addq	$32, %rax
	jmp	.Lloop4
.Lloop4_done:

	/*
	 * 2-element leftover loop (0 or 1 iteration here): one xmm (16 bytes).
	 * NOTE: 128-bit VEX ops zero the upper lanes of the destination, so
	 * they must NOT touch ymm0..ymm3 (whose lanes 2..3 are still live).
	 * Hence the tail accumulates in xmm8, which is folded in later.
	 */
.Lloop2:
	cmpq	%rax, %r10			/* end2 <= p -> done */
	jbe	.Lloop2_done
	vmovupd	(%rax), %xmm4
	vmulpd	%xmm4, %xmm4, %xmm4
	vaddpd	%xmm4, %xmm8, %xmm8
	addq	$16, %rax
	jmp	.Lloop2
.Lloop2_done:

	/*
	 * Scalar tail (0 or 1 element here).
	 */
.Lloop1:
	cmpq	%rax, %r11			/* endN <= p -> done */
	jbe	.Lloop1_done
	vmovsd	(%rax), %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vaddsd	%xmm4, %xmm8, %xmm8
	addq	$8, %rax
	jmp	.Lloop1
.Lloop1_done:

	/*
	 * Horizontal reduction:
	 *   ymm0..ymm3 (16 lanes)  ->  scalar sum in xmm0
	 */
	vaddpd	%ymm1, %ymm0, %ymm0
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0		/* 4 partial sums in ymm0 */
	vextractf128	$1, %ymm0, %xmm1	/* high 128 bits           */
	vaddpd	%xmm1, %xmm0, %xmm0		/* 2 partial sums          */
	vunpckhpd %xmm0, %xmm0, %xmm1		/* copy the high double    */
	vaddsd	%xmm1, %xmm0, %xmm0		/* scalar sum of squares   */

	/* fold the 2-element/scalar tail: xmm8 has the two pair lanes */
	vunpckhpd %xmm8, %xmm8, %xmm4
	vaddsd	%xmm4, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm0, %xmm0

	/* result = sqrt( sum of squares ) */
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2

	.section	.note.GNU-stack,"",@progbits
