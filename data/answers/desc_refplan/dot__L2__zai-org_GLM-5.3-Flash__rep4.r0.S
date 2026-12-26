# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx; result in xmm0.

	.text
	.globl dot
	.type dot, @function
dot:
	# rax = n & -4  (largest multiple of 4 <= n)
	movq	%rdi, %rax
	andq	$-4, %rax

	# clear vector accumulator
	vxorpd	%ymm0, %ymm0, %ymm0

	# rcx = 0 (element index)
	xorl	%ecx, %ecx

.Lvector_loop:
	cmpq	%rax, %rcx
	jae	.Lreduce

	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0

	addq	$4, %rcx
	jmp	.Lvector_loop

.Lreduce:
	# fold high 128 bits into low 128 bits
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	# fold the two remaining lanes
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# scalar tail: i (rcx) from rax to n
.Lscalar_loop:
	cmpq	%rdi, %rcx
	jae	.Ldone

	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	incq	%rcx
	jmp	.Lscalar_loop

.Ldone:
	vzeroupper
	ret
	.size dot, .-dot
