# double nrm2(long n, const double *x)
# Computes sqrt(sum of x[i]^2) for i in [0, n).
# Uses AVX (256-bit) for the vector part, scalar for the tail.
# System V AMD64 ABI, GNU assembler, AT&T syntax.

	.text
	.globl nrm2
	.type  nrm2, @function
nrm2:
	# rdi = n, rsi = x
	# rcx = element index i, rax = n & -4 (vectorizable element count)
	# ymm0 = accumulator of squares, ymm1 = temp

	movq	%rdi, %rax
	andq	$-4, %rax		# rax = largest multiple of 4 <= n
	xorl	%ecx, %ecx		# i = 0
	vxorpd	%xmm0, %xmm0, %xmm0

.Lvector_loop:
	cmpq	%rax, %rcx
	jae	.Lvector_done
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	%ymm1, %ymm1, %ymm1	# square the four elements
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate
	addq	$4, %rcx
	jmp	.Lvector_loop

.Lvector_done:
	# Reduce the four lanes into the low lane of xmm0.
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0	# lanes {0,1} + lanes {2,3}
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1 = lane 1 of xmm0
	vaddsd	%xmm1, %xmm0, %xmm0	# sum all four lanes into the low lane

	# Scalar tail: elements from rax to n-1 (i.e., 0..3 leftover elements).
	vxorpd	%xmm1, %xmm1, %xmm1
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jae	.Lscalar_done
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1	# x[i] * x[i]
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar_loop

.Lscalar_done:
	vsqrtsd	%xmm0, %xmm0, %xmm0	# sqrt(low lane) -> xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2
