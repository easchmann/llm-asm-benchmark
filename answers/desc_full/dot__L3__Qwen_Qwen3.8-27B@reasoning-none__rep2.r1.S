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

	# We'll use a simple loop with SSE2 for 2 doubles at a time (16 bytes)
	# Handle 2 doubles per iteration

.Lloop_start:
	cmpq	$2, %rax
	jl	.Ltail

	# Process 2 doubles at a time using SSE2 (128-bit)
	# Load 2 doubles from x
	movupd	%xmm1, (%rcx)
	# Load 2 doubles from y
	movupd	%xmm2, (%r8)

	# Multiply
	mulpd	%xmm1, %xmm2

	# Accumulate
	addpd	%xmm0, %xmm2

	# Advance pointers
	addq	$16, %rcx
	addq	$16, %r8
	subq	$2, %rax
	jmp	.Lloop_start

.Ltail:
	# Handle remaining elements (0 to 1)
	cmpq	$0, %rax
	je	.Ldone

	# Handle 1 element
	# Load x[i] into xmm1
	movsd	(%rcx), %xmm1
	# Load y[i] into xmm2
	movsd	(%r8), %xmm2
	# Multiply
	mulsd	%xmm1, %xmm2
	# Add to accumulator
	addsd	%xmm2, %xmm0

.Ldone:
	# Return in xmm0
	ret

	.size dot, .-dot
	.section .note.GNU-stack, "", %progbits
