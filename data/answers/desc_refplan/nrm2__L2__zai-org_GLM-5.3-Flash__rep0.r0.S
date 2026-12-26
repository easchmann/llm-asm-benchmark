# double nrm2(long n, const double *x)
# Returns sqrt(sum over i of x[i]^2).
# System V AMD64: n in rdi, x in rsi, result in xmm0.

	.text
	.globl nrm2
nrm2:
	# ymm0 = vector accumulator of squares
	vxorpd	%ymm0, %ymm0, %ymm0

	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n - (n % 4), the vector-loop bound
	xorq	%rcx, %rcx		# rcx = element index i

.Lvec_loop:
	cmpq	%rax, %rcx
	jae	.Lreduce

	vmovupd	(%rsi,%rcx,8), %ymm1	# load x[i..i+3]
	vmulpd	%ymm1, %ymm1, %ymm1	# square each element
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate
	addq	$4, %rcx
	jmp	.Lvec_loop

.Lreduce:
	# Reduce the 4 lanes of ymm0 into the low lane of xmm0.
	vextractf128	$1, %ymm0, %xmm1	# high 128 bits -> xmm1
	vaddpd	%xmm1, %xmm0, %xmm0		# lane0 += lane2, lane1 += lane3
	vunpckhpd	%xmm0, %xmm0, %xmm1	# xmm1[63:0] = lane1 sum
	vaddsd	%xmm1, %xmm0, %xmm0		# xmm0 lane0 = total

.Ltail_loop:
	cmpq	%rdi, %rcx
	jae	.Ldone

	vmovsd	(%rsi,%rcx,8), %xmm1	# load x[i]
	vmulsd	%xmm1, %xmm1, %xmm1	# square it
	vaddsd	%xmm1, %xmm0, %xmm0	# accumulate
	incq	%rcx
	jmp	.Ltail_loop

.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0	# sqrt of the low lane
	vzeroupper
	ret
