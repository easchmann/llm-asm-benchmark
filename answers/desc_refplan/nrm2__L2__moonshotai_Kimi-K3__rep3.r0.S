/* nrm2: Euclidean norm of a double vector.
 *
 * double nrm2(long n, const double *x)
 *
 * System V calling convention:
 *   n   in rdi
 *   x   in rsi
 *   returns in xmm0
 *
 * Only caller-saved registers are used (rax, rcx, xmm0, xmm1, ymm0, ymm1).
 */

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	vxorpd	%ymm0, %ymm0, %ymm0	# ymm0 = accumulator of squares = 0
	xorl	%ecx, %ecx		# i = 0
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n rounded down to multiple of 4

	/* Vector loop: process 4 doubles per iteration */
.Lvec_loop:
	cmpq	%rax, %rcx
	jge	.Lvec_done
	vmovupd	(%rsi,%rcx,8), %ymm1	# ymm1 = x[i .. i+3]
	vmulpd	%ymm1, %ymm1, %ymm1	# ymm1 = x[i..i+3]^2
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate
	addq	$4, %rcx
	jmp	.Lvec_loop
.Lvec_done:

	/* Horizontal reduction: sum the four lanes of ymm0 into xmm0[0] */
	vextractf128 $1, %ymm0, %xmm1	# xmm1 = lanes 2,3
	vaddpd	%xmm1, %xmm0, %xmm0	# xmm0 = [l0+l2, l1+l3]
	vshufpd	$1, %xmm0, %xmm0, %xmm1	# xmm1[0] = xmm0[1]
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0[0] = total sum of squares so far

	/* Scalar loop: handle the tail (i < n) */
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jge	.Lscalar_done
	vmovsd	(%rsi,%rcx,8), %xmm1	# xmm1 = x[i]
	vmulsd	%xmm1, %xmm1, %xmm1	# xmm1 = x[i]^2
	vaddsd	%xmm1, %xmm0, %xmm0	# accumulate
	incq	%rcx
	jmp	.Lscalar_loop
.Lscalar_done:

	vsqrtsd	%xmm0, %xmm0, %xmm0	# xmm0 = sqrt(sum of squares)
	vzeroupper
	ret
	.size	nrm2, .-nrm2

	.section .note.GNU-stack,"",@progbits
