	.text
	.globl dot
	.type dot, @function

dot:
	movq	%rdi, %rcx          # rcx = n (remaining elements)
	vxorpd	%xmm0, %xmm0, %xmm0  # accumulator = 0

	# Vectorized loop: process 4 doubles at a time
	.align 4
.Lvec_loop:
	cmpq	$4, %rcx
	jl	.Lscalar_loop

	vmovupd	(%rsi), %ymm1      # load 4 doubles from x
	vmovupd	(%rdx), %ymm2      # load 4 doubles from y
	vmulpd	%ymm2, %ymm1, %ymm1 # ymm1 = x[i..i+3] * y[i..i+3]
	vaddpd	%ymm1, %ymm0, %ymm0 # accumulate

	addq	$32, %rsi            # advance x by 4 doubles (32 bytes)
	addq	$32, %rdx            # advance y by 4 doubles (32 bytes)
	subq	$4, %rcx             # decrement remaining count by 4

	jmp	.Lvec_loop

	# Scalar tail loop: process remaining 0-3 elements
.Lscalar_loop:
	testq	%rcx, %rcx
	je	.Ldone

.Lscalar_body:
	vmovsd	(%rsi), %xmm1       # load x[i]
	vmovsd	(%rdx), %xmm2       # load y[i]
	vmulsd	%xmm2, %xmm1, %xmm1 # xmm1 = x[i] * y[i]
	vaddsd	%xmm1, %xmm0, %xmm0 # accumulate into low double of xmm0

	addq	$8, %rsi
	addq	$8, %rdx
	decq	%rcx

	jnz	.Lscalar_body

.Ldone:
	vzeroupper
	ret
