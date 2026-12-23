# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.
# AVX (256-bit) vector loop with separate multiply/add (no FMA),
# scalar SSE2 tail for n mod 4 remaining elements.

	.text
	.globl	dot
	.type	dot, @function
dot:
	# 1. Clear the 4-lane vector accumulator.
	vxorpd	%ymm0, %ymm0, %ymm0

	# rax = n & -4 : number of elements processed by the vector loop.
	movq	%rdi, %rax
	andq	$-4, %rax

	xorl	%ecx, %ecx		# i = 0

.Lvector_loop:
	# 2. Vector part: while (i < rax), i += 4
	cmpq	%rax, %rcx
	jae	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1	# x[i..i+3], unaligned load
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	jmp	.Lvector_loop

.Lreduce:
	# 3. Horizontal reduction of ymm0 into xmm0 (low double).
	vextractf128	$1, %ymm0, %xmm1	# xmm1 = [a2, a3]
	addpd	%xmm1, %xmm0		# xmm0 = [a0+a2, a1+a3]
	unpckhpd  %xmm0, %xmm0		# xmm0 = [a1+a3, a1+a3]
	addsd	%xmm0, %xmm0		# xmm0 = a0+a1+a2+a3

.Lscalar_loop:
	# 4. Scalar part: for (i = n&-4; i < n; i++) acc += x[i]*y[i];
	movq	%rax, %rcx
	cmpq	%rdi, %rcx
	jae	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1	# x[i]
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	addsd	%xmm1, %xmm0
	incq	%rcx
	jmp	.Lscalar_loop

.Ldone:
	# 5. Result already in xmm0; clear upper AVX state and return.
	vzeroupper
	ret
	.size	dot, .-dot
