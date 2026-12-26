# double nrm2(long n, const double *x)
# GNU assembler, AT&T syntax, x86-64 System V
# Uses AVX (256-bit) for the main loop, scalar SSE2 for the tail.

	.text
	.globl nrm2
	.type nrm2, @function
nrm2:
	# rdi = n, rsi = x
	vxorpd	%ymm0, %ymm0, %ymm0        # accumulator of squares = 0

	# rax = n & -4  (largest multiple of 4 <= n)
	movq	%rdi, %rax
	andq	$-4, %rax

	# vector loop: i = 0 .. rax-1 step 4
	xorq	%rcx, %rcx                 # i = 0
	cmpq	%rax, %rcx
	jnb	.Lreduce
.Lvec:
	vmovupd	(%rsi,%rcx,8), %ymm1       # load x[i..i+3] (unaligned ok)
	vmulpd	%ymm1, %ymm1, %ymm1        # square each element
	vaddpd	%ymm1, %ymm0, %ymm0        # accumulate
	addq	$4, %rcx
	cmpq	%rax, %rcx
	jb	.Lvec

.Lreduce:
	# reduce 4 lanes into low lane of xmm0
	vextractf128	$1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0        # lanes 2,3 added into lanes 0,1
	vunpckhpd	%xmm0, %xmm0, %xmm1    # high lane into low
	vaddsd	%xmm1, %xmm0, %xmm0        # total sum of squares in xmm0 low

	# scalar loop for the tail elements: i = rax .. n-1
	movq	%rax, %rcx
	cmpq	%rdi, %rcx
	jnb	.Lsqrt
.Ltail:
	vmovsd	(%rsi,%rcx,8), %xmm1       # x[i]
	vmulsd	%xmm1, %xmm1, %xmm1        # x[i] * x[i]
	vaddsd	%xmm1, %xmm0, %xmm0
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Ltail

.Lsqrt:
	vsqrtsd	%xmm0, %xmm0, %xmm0
	vzeroupper
	ret
.Lsize:
	.size nrm2, .Lsize - nrm2
