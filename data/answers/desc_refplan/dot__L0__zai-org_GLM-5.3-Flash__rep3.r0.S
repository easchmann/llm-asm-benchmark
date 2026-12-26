# double dot(long n, const double *x, const double *y)
# AT&T syntax, System V x86-64 Linux
# Uses AVX (256-bit), no FMA, no AVX-512.

	.text
	.globl dot
	.type  dot, @function
dot:
	# n in %rdi, x in %rsi, y in %rdx

	# rax = n & -4  (largest multiple of 4 <= n)
	movq	%rdi, %rax
	andq	$-4, %rax

	# clear vector accumulator
	vxorpd	%ymm0, %ymm0, %ymm0

	# rcx = index i = 0; vector loop while i < rax, step 4
	xorl	%ecx, %ecx
.Lvector:
	cmpq	%rax, %rcx
	jge	.Lreduce
	vmovupd	(%rsi,%rcx,8), %ymm1
	vmulpd	(%rdx,%rcx,8), %ymm1, %ymm1
	vaddpd	%ymm1, %ymm0, %ymm0
	addq	$4, %rcx
	jmp	.Lvector

.Lreduce:
	# fold upper 128 bits into lower 128 bits
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	# fold high lane into low lane
	vunpckhpd	%xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	# scalar tail: while rcx < n
.Lscalar:
	cmpq	%rdi, %rcx
	jge	.Ldone
	vmovsd	(%rsi,%rcx,8), %xmm1
	vmulsd	(%rdx,%rcx,8), %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	incq	%rcx
	jmp	.Lscalar

.Ldone:
	vzeroupper
	ret
	.size	dot, .-dot
