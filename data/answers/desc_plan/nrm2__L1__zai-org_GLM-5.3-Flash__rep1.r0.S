	.text
	.globl nrm2
	.type	nrm2, @function
# double nrm2(long n, const double *x)
# RDI = n, RSI = x, result in XMM0
nrm2:
	# YMM1 = zeroed 4-lane accumulator
	vxorpd	%ymm1, %ymm1, %ymm1

	# ---- main AVX loop: blocks of 4 doubles ----
	movq	%rdi, %rax
	shrq	$2, %rax
	je	.Ltail			# fewer than 4 elements

.Lmain:
	vmovupd	(%rsi), %ymm2		# load 4 doubles (unaligned)
	vmulpd	%ymm2, %ymm2, %ymm2	# square them in place
	vaddpd	%ymm2, %ymm1, %ymm1	# accumulate into 4 lanes
	addq	$32, %rsi
	decq	%rax
	jne	.Lmain

	# ---- horizontal reduction of the 4-lane accumulator ----
	vextractf128	$1, %ymm1, %xmm3	# high lane pair into XMM3
	vaddpd	%xmm3, %xmm1, %xmm1	# lane0 = s0+s2, lane1 = s1+s3
	movhlps	%xmm1, %xmm3		# XMM3 = s1+s3
	addsd	%xmm3, %xmm1		# XMM1 lane0 = total sum

.Ltail:
	# ---- scalar tail loop: remaining n & 3 elements ----
	movq	%rdi, %rax
	andq	$3, %rax
	je	.Ldone

.Ltailloop:
	vmovsd	(%rsi), %xmm3		# load one double
	vmulsd	%xmm3, %xmm3, %xmm3	# square it
	vaddsd	%xmm3, %xmm1, %xmm1	# accumulate
	addq	$8, %rsi
	decq	%rax
	jne	.Ltailloop

.Ldone:
	# ---- result: sqrt of the total sum ----
	vsqrtsd	%xmm1, %xmm0, %xmm0
	vzeroupper
	ret
	.size	nrm2, .-nrm2
	.section	.note.GNU-stack,"",@progbits
