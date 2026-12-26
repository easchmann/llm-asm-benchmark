# double nrm2(long n, const double *x)
# Returns sqrt(sum of x[i]^2) for i in [0, n).
# Uses AVX (256-bit) for the bulk, scalar SSE tail.
# Assemble with: gcc -c nrm2.S  (GNU assembler, AT&T syntax)

	.text
	.globl	nrm2
	.type	nrm2, @function
nrm2:
	# n in %rdi, x in %rsi
	vxorpd	%ymm0, %ymm0, %ymm0	# vector accumulator of squares
	movq	%rdi, %rax
	andq	$-4, %rax		# rax = n & -4 (largest multiple of 4 <= n)
	xorl	%ecx, %ecx		# i = 0
	cmpq	%rax, %rcx
	jae	.Lreduce		# n < 4: skip vector loop

.Lvec_loop:
	vmovupd	(%rsi,%rcx,8), %ymm1	# load x[i..i+3] (may be unaligned)
	vmulpd	%ymm1, %ymm1, %ymm1	# square each element
	vaddpd	%ymm1, %ymm0, %ymm0	# accumulate
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvec_loop

.Lreduce:
	# Reduce the 4 accumulator lanes into the low lane of %xmm0
	vextractf128	$1, %ymm0, %xmm1	# high two lanes
	vaddpd		%xmm1, %xmm0, %xmm0	# combine high+low pairs
	vunpckhpd	%xmm0, %xmm0, %xmm1	# lane 1 into low position
	vaddsd		%xmm1, %xmm0, %xmm0	# total sum of squares in xmm0 low lane

.Lscalar_loop:
	cmpq	%rdi, %rcx		# while i < n
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1	# x[i]
	vmulpd	%xmm1, %xmm1, %xmm1	# square
	vaddsd	%xmm1, %xmm0, %xmm0	# accumulate
	incq	%rcx
	jmp	.Lscalar_loop

.Ldone:
	vsqrtsd	%xmm0, %xmm0, %xmm0	# sqrt of the low lane
	vzeroupper
	ret
	.size	nrm2, .-nrm2
