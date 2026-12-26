	.text
	.globl dot
	.type dot, @function
dot:
	# Arguments:
	# %rdi = n
	# %rsi = x
	# %rdx = y
	# Return in %xmm0

	movq	%rdi, %rax          # rax = n
	cmpq	$0, %rax
	jle	.Ldone              # n <= 0, return 0 (but n >= 1 per spec)

	# Load pointers
	movq	%rsi, %rcx          # rcx = x
	movq	%rdx, %r8           # r8 = y

	# Initialize accumulator
	pxor	%xmm0, %xmm0        # acc = 0

	# We'll use a simple loop with SSE2/AVX for 4 doubles at a time (32 bytes)
	# Let's do unrolled processing: handle 4 doubles per iteration

	# Use %rax as counter
.Lloop_start:
	cmpq	$4, %rax
	jl	.Ltail

	# Process 4 doubles at a time using AVX (256-bit) for 4 doubles
	# Or we can use SSE2 with two 128-bit loads
	# Let's use AVX2 for efficiency: vmulps isn't for doubles, use vpmulsd

	# Load 4 doubles from x
	vmovupd	%xmm1, (%rcx)
	vmovupd	%xmm2, 16(%rcx)
	# Load 4 doubles from y
	vmovupd	%xmm3, (%r8)
	vmovupd	%xmm4, 16(%r8)

	# Multiply
	vmulpd	%xmm1, %xmm1, %xmm3
	vmulpd	%xmm2, %xmm2, %xmm4

	# Accumulate
	vaddpd	%xmm0, %xmm0, %xmm3
	vaddpd	%xmm0, %xmm0, %xmm4

	# Advance pointers
	addq	$32, %rcx
	addq	$32, %r8
	subq	$4, %rax
	jmp	.Lloop_start

.Ltail:
	# Handle remaining elements (0 to 3)
	# Use a loop for the tail
	cmpq	$0, %rax
	je	.Ldone

	# Initialize tail accumulator - we'll use scalar or small vector ops
	# For simplicity, let's do element by element for the tail
.Ltail_loop:
	# Load x[i] into xmm1
	movsd	(%rcx), %xmm1
	# Load y[i] into xmm2
	movsd	(%r8), %xmm2
	# Multiply
	mulsd	%xmm1, %xmm2
	# Add to accumulator
	addsd	%xmm2, %xmm0

	# Advance
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rax
	jne	.Ltail_loop

.Ldone:
	# Return in xmm0
	vzeroupper                # Clear YMM state if using AVX
	ret

	.size dot, .-dot
	.section .note.GNU-stack, "", %progbits
