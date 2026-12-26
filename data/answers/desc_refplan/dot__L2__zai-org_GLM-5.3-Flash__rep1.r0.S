# double dot(long n, const double *x, const double *y)
# System V AMD64: n in rdi, x in rsi, y in rdx, result in xmm0.
# AVX (no AVX-512). Computes sum of x[i]*y[i], 4 doubles per iteration,
# remainder handled scalarly.

	.text
	.globl dot
	.type  dot, @function
dot:
	# rax = n & -4  (number of elements handled by the vector loop)
	movq	%rdi, %rax
	andq	$-4, %rax

	vxorpd	%ymm0, %ymm0, %ymm0	# accumulator (4 partial sums)

	# rcx = byte offset, i from 0 while (i < rax), step 8 bytes per element * 4
	xorl	%ecx, %ecx
.Lvector:
	cmpq	%rax, %rcx
	jae	.Lreduce
	vmovupd	(%rsi,%rcx), %ymm1
	vmulpd	(%rdx,%rcx), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$32, %rcx
	jmp	.Lvector

.Lreduce:
	# horizontal add: ymm0 -> xmm0 low lane
	vextractf128	$1, %ymm0, %xmm1
	vaddpd		%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd		%xmm1, %xmm0, %xmm0

	# scalar tail: remaining n mod 4 elements
	movq	%rdi, %rcx		# rcx = n
	subq	%rax, %rcx		# rcx = n - (n & -4) = n mod 4  (tail count)
	movq	%rax, %r8		# r8 = element index where the tail starts
	testq	%rcx, %rcx
	je	.Ldone
	leaq	(%rsi,%r8,8), %rsi	# x + i
	leaq	(%rdx,%r8,8), %rdx	# y + i
.Lscalar:
	vmulsd	(%rsi), %xmm0, %xmm1	# xmm1 = x[i]*... wait: need acc * not
	# redo: acc = acc + x[i]*y[i]
	vmovsd	(%rsi), %xmm1
	vmulsd	(%rdx), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decl	%ecx
	jne	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot
