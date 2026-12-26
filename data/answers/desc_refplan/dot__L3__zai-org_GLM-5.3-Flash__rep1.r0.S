# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.
# Uses AVX (256-bit), no FMA, no AVX-512.

	.text
	.globl dot
	.type dot, @function
dot:
	# rax = n & -4   (largest multiple of 4 not exceeding n)
	movq	rdi, %rax
	andq	$-4, %rax

	# ymm0 = accumulator (4 partial sums), cleared
	vxorpd	%ymm0, %ymm0, %ymm0

	# rcx = element index i
	xorl	%ecx, %ecx
	cmpq	%rax, %rcx
	jge	.Lreduce

.Lvec:
	# load x[i..i+3] and y[i..i+3], multiply, accumulate
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jl	.Lvec

.Lreduce:
	# fold upper 128 bits onto lower 128 bits
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	# fold the two lanes together
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# scalar tail: i = rax; while i < n: xmm0 += x[i]*y[i]
	movq	%rax, %rcx
	cmpq	%rdi, %rcx
	jge	.Ldone

.Lscalar:
	vmulsd	(%rsi,%rcx,8), (%rdx,%rcx,8), %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	cmpq	%rdi, %rcx
	jl	.Lscalar

.Ldone:
	vzeroupper
	ret

	.size dot, .-dot
	.section	.note.GNU-stack,"",@progbits
