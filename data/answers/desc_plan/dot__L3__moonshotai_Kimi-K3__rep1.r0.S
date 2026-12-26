	.text
	.globl	dot
	.type	dot, @function

/* double dot(long n, const double *x, const double *y)
 *
 *   %rdi = n
 *   %rsi = x
 *   %rdx = y
 *
 * Leaf function: uses only caller-saved registers, no stack, no calls.
 * 16-wide main loop with four AVX accumulators, 4-wide secondary loop,
 * horizontal reduction, then a scalar tail of at most 3 elements.
 * Result returned in %xmm0.
 */
dot:
	/* Precompute loop bounds:
	 *   %rcx = n & ~15  (bound for 16-elements-per-iteration loop)
	 *   %r8  = n & ~3   (bound for 4-elements-per-iteration loop)
	 */
	movq	%rdi, %rcx
	andq	$-16, %rcx
	movq	%rdi, %r8
	andq	$-4, %r8

	/* Zero four independent 4-wide double accumulators. */
	vxorpd	%ymm0, %ymm0, %ymm0
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	xorl	%eax, %eax		/* i = 0 */

	/* ---------------- Loop A: 16 elements per iteration ---------------- */
	cmpq	%rcx, %rax
	jge	.LA_done
.LA:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi,%rax,8), %ymm4
	vmulpd	32(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm1, %ymm1

	vmovupd	64(%rsi,%rax,8), %ymm4
	vmulpd	64(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm2, %ymm2

	vmovupd	96(%rsi,%rax,8), %ymm4
	vmulpd	96(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm3, %ymm3

	addq	$16, %rax
	cmpq	%rcx, %rax
	jl	.LA
.LA_done:

	/* ----------------- Loop B: 4 elements per iteration ---------------- */
	cmpq	%r8, %rax
	jge	.LB_done
.LB:
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	(%rdx,%rax,8), %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	addq	$4, %rax
	cmpq	%r8, %rax
	jl	.LB
.LB_done:

	/* ------------- Horizontal reduction of the 16 lanes -------------- */
	vaddpd	%ymm1, %ymm0, %ymm0	/* merge accumulator pairs      */
	vaddpd	%ymm3, %ymm2, %ymm2
	vaddpd	%ymm2, %ymm0, %ymm0	/* %ymm0 now holds 4 lane sums  */

	vextractf128	$1, %ymm0, %xmm1	/* high half -> %xmm1        */
	vaddpd	%xmm1, %xmm0, %xmm0	/* %xmm0 now holds 2 lane sums */
	vunpckhpd	%xmm0, %xmm0, %xmm1	/* high lane -> %xmm1.lo     */
	vaddsd	%xmm1, %xmm0, %xmm0	/* scalar sum in %xmm0.lo      */

	/* ------------------ Loop C: scalar tail (0-3 elements) ----------- */
	cmpq	%rdi, %rax
	jge	.LC_done
.LC:
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	(%rdx,%rax,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	addq	$1, %rax
	cmpq	%rdi, %rax
	jl	.LC
.LC_done:

	vzeroupper
	ret
	.size	dot, .-dot

	.section	.note.GNU-stack,"",@progbits
