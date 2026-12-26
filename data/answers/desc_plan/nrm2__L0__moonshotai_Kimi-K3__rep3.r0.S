# nrm2.S -- double nrm2(long n, const double *x)
# Computes sqrt(sum_{i=0}^{n-1} x[i]^2).
# System V AMD64: n in %rdi, x in %rsi; result returned in %xmm0.
# AVX (256-bit) main loop, 4 independent accumulators (16 doubles/iter),
# SSE2 (VEX form) scalar tail. No library calls; vsqrtsd used for sqrt.

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	endbr64

	movq	%rdi, %rcx
	andq	$-16, %rcx		# rcx = vec_limit = n & -16 (16*floor(n/16))
	xorl	%eax, %eax		# rax = i = 0

	vxorpd	%ymm0, %ymm0, %ymm0	# four partial-sum accumulators
	vxorpd	%ymm1, %ymm1, %ymm1
	vxorpd	%ymm2, %ymm2, %ymm2
	vxorpd	%ymm3, %ymm3, %ymm3

	cmpq	%rcx, %rax
	jge	.Lreduce		# skip main loop if n < 16

	.p2align 4
.Lvec_loop:				# process 16 doubles per iteration
	vmovupd	(%rsi,%rax,8), %ymm4
	vmulpd	%ymm4, %ymm4, %ymm4
	vaddpd	%ymm4, %ymm0, %ymm0

	vmovupd	32(%rsi,%rax,8), %ymm5
	vmulpd	%ymm5, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm1, %ymm1

	vmovupd	64(%rsi,%rax,8), %ymm6
	vmulpd	%ymm6, %ymm6, %ymm6
	vaddpd	%ymm6, %ymm2, %ymm2

	vmovupd	96(%rsi,%rax,8), %ymm7
	vmulpd	%ymm7, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm3, %ymm3

	addq	$16, %rax
	cmpq	%rcx, %rax
	jl	.Lvec_loop

.Lreduce:				# fold ymm0..3 into scalar in xmm0
	vaddpd	%ymm1, %ymm0, %ymm0	# acc0 += acc1
	vaddpd	%ymm3, %ymm2, %ymm2	# acc2 += acc3
	vaddpd	%ymm2, %ymm0, %ymm0	# acc0 += acc2
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = high 128 bits
	vaddpd	%xmm1, %xmm0, %xmm0	# now two partial doubles in xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 = high double
	vaddsd	%xmm1, %xmm0, %xmm0	# xmm0_lo = scalar s

	cmpq	%rdi, %rax
	jge	.Lsqrt			# skip tail if n % 16 == 0

	.p2align 4
.Ltail:					# 0..15 leftover elements, one at a time
	vmovsd	(%rsi,%rax,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Ltail

.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0	# result = sqrt(s)
	vzeroupper
	ret

	.size	nrm2, .-nrm2
	.section .note.GNU-stack,"",@progbits
