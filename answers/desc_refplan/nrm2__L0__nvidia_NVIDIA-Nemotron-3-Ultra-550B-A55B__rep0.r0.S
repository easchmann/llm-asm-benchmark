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
	mov	%rax, %rdx
	shr	$2, %rdx		/* rdx = n / 4 (vector count) */
	test	%rdx, %rdx
	jz	.scalar_start		/* n < 4, go to scalar only */

	/* Vector loop: process 4 doubles per iteration */
	vxorpd	%ymm0, %ymm0, %ymm0	/* clear accumulator */
	xor	%rcx, %rcx		/* rcx = vector index */

.align 16
.vector_loop:
	vmovupd	(%rsi, %rcx, 8), %ymm1	/* load 4 doubles (32 bytes) */
	vmulpd	%ymm1, %ymm1, %ymm1	/* square */
	vaddpd	%ymm1, %ymm0, %ymm0	/* accumulate */
	inc	%rcx
	cmp	%rdx, %rcx
	jl	.vector_loop

	/* Reduce ymm0 (4 lanes) to xmm0 (1 lane) */
	vextractf128 $1, %ymm0, %xmm1	/* high 128 bits */
	vaddpd	%xmm1, %xmm0, %xmm0	/* add high to low */
	vhaddpd	%xmm0, %xmm0, %xmm0	/* horizontal add: xmm0[0] = sum of 4 */

	/* Set up scalar loop for remainder */
	lea	(%rdx, %rdx, 2), %rcx	/* rcx = 4 * (n/4) = elements processed */
	sub	%rcx, %rax		/* rax = remainder (0..3) */
	jz	.sqrt

	/* Scalar loop: process remaining 0..3 elements */
.align 4
.scalar_loop:
	vmovsd	(%rsi, %rcx, 8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	inc	%rcx
	dec	%rax
	jnz	.scalar_loop

.sqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret

/* Scalar-only path for n < 4 */
.scalar_start:
	vxorpd	%xmm0, %xmm0, %xmm0
	xor	%rcx, %rcx
	mov	%rdi, %rax		/* rax = n */
	jmp	.scalar_loop

	.size nrm2, .-nrm2
