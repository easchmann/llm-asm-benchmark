	.text
	.globl	nrm2
	.type	nrm2, @function

/*
 * double nrm2(long n, const double *x)
 *
 * rdi = n (>= 1, number of elements)
 * rsi = x (pointer to n doubles)
 * xmm0 = return value: sqrt(sum_{i=0}^{n-1} x[i]^2)
 *
 * Register use:
 *   rax  = n & -4        (end index of the vector part)
 *   rcx  = i             (element index)
 *   ymm0 = vector accumulator of squared elements
 *   ymm1/xmm1 = temporary
 * Only caller-saved registers are used; no stack frame.
 * AVX 256-bit instructions, unaligned loads, no AVX-512.
 */
nrm2:
	vxorpd	%ymm0, %ymm0, %ymm0	/* accumulator = 0 */
	movq	%rdi, %rax
	andq	$-4, %rax		/* rax = n & -4 */
	xorq	%ecx, %ecx		/* i = 0 */

	/* vector part: process 4 doubles per iteration */
.Lvec_loop:
	cmpq	%rax, %rcx
	jae	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1	/* load x[i..i+3] */
	vmulpd	%ymm1, %ymm1, %ymm1	/* square each lane */
	vaddpd	%ymm1, %ymm0, %ymm0	/* accumulate */
	addq	$4, %rcx
	jmp	.Lvec_loop

	/* horizontal reduction: 4 lanes -> low lane of xmm0 */
.Lreduce:
	vextractf128 $1, %ymm0, %xmm1	/* upper 128 bits */
	vaddpd	%xmm1, %xmm0, %xmm0	/* fold onto lower 128 bits */
	vunpckhpd %xmm0, %xmm0, %xmm1	/* lane 1 -> lane 0 */
	vaddsd	%xmm1, %xmm0, %xmm0	/* sum both lanes */

	/* scalar tail: handles n % 4 remaining elements */
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jae	.Lsqrt
	vmovsd	(%rsi,%rcx,8), %xmm1	/* load x[i] */
	vmulsd	%xmm1, %xmm1, %xmm1	/* square it */
	vaddsd	%xmm1, %xmm0, %xmm0	/* accumulate */
	incq	%rcx
	jmp	.Lscalar_loop

	/* sqrt of the low double lane; result returned in xmm0 */
.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size	nrm2, .-nrm2
	.section .note.GNU-stack,"",@progbits
