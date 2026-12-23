	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	/* %rdi = n, %rsi = x */
	movq	%rdi, %rax
	andq	$-4, %rax		/* %rax = n & -4 (largest multiple of 4 <= n) */
	xorq	%rcx, %rcx		/* i = 0 */
	vxorpd	%ymm0, %ymm0, %ymm0	/* vector accumulator of squares = 0 */

	/* Vector loop: process 4 doubles per iteration */
.Lvec:
	cmpq	%rax, %rcx
	jae	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm1, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm0, %ymm1
	addq	$4, %rcx
	jmp	.Lvec

	/* Reduce the four accumulator lanes into the low lane of xmm0 */
.Lreduce:
	testq	%rax, %rax
	je	.Lscalar_setup
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	movhlps	%xmm0, %xmm1
	addsd	%xmm1, %xmm0
	vzeroupper

	/* Scalar tail: i from rax to n-1 */
.Lscalar_setup:
	movq	%rax, %rcx
.Lscalar:
	cmpq	%rdi, %rcx
	jae	.Ldone
	vaddsd	(%rsi,%rcx,8), %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	ret
	.size	nrm2, .-nrm2
