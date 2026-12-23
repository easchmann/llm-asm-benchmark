/*
 * double nrm2(long n, const double *x)
 * Compute the Euclidean norm of a double array using AVX.
 */
	.section .text
	.align 16
	.globl nrm2
	.type nrm2, @function
nrm2:
	/* rdi = n, rsi = x */
	mov	%rdi, %rax		/* rax = n */
	mov	%rax, %rdx		/* rdx = n (save for scalar loop) */
	and	$-4, %rax		/* rax = n & -4 (largest multiple of 4 <= n) */

	/* Clear low 128 bits of accumulator (used for scalar and final result) */
	vxorpd	%xmm0, %xmm0, %xmm0

	test	%rax, %rax
	jz	.scalar_loop		/* n < 4: skip vector part */

	/* Clear full 256-bit accumulator for vector loop */
	vxorpd	%ymm0, %ymm0, %ymm0
	xor	%rcx, %rcx		/* rcx = element index */

.align 16
.vector_loop:
	vmovupd	(%rsi, %rcx, 8), %ymm1	/* load 4 doubles (32 bytes) */
	vmulpd	%ymm1, %ymm1, %ymm1		/* square */
	vaddpd	%ymm1, %ymm0, %ymm0		/* accumulate */
	add	$4, %rcx
	cmp	%rax, %rcx
	jl	.vector_loop

	/* Reduce ymm0 (4 lanes) to xmm0 (1 lane) */
	vextractf128 $1, %ymm0, %xmm1	/* high 128 bits -> xmm1 */
	vaddpd	%xmm1, %xmm0, %xmm0	/* add high to low */
	/* Horizontal add of the two remaining lanes */
	vmovhlps %xmm0, %xmm1, %xmm1	/* move high 64 bits to low 64 bits of xmm1 */
	vaddsd	%xmm1, %xmm0, %xmm0	/* sum the two lanes */

	/* rcx now equals rax (elements processed by vector loop) */
.scalar_loop:
	cmp	%rdx, %rcx		/* compare with n */
	jge	.sqrt
	vmovsd	(%rsi, %rcx, 8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%rcx
	jmp	.scalar_loop

.sqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

	.size nrm2, .-nrm2
