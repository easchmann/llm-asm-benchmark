	.text
	.globl dot
	.type dot, @function
	.align 16

dot:
	# Args:
	#   %rdi = n
	#   %rsi = x
	#   %rdx = y
	# Return: %xmm0

	# Check if n is small or handle in general way
	# We'll use a simple loop with SSE2, but for better performance
	# we could use unrolled loops. Let's do a reasonably optimized version.

	# Convert n to a counter
	movq	%rdi, %rcx       # rcx = n (loop counter)

	# Initialize accumulator
	pxor	%xmm0, %xmm0

	# If n == 0, return 0 (but problem says n >= 1)
	cmpq	$0, %rcx
	je	.Ldone

	# Load pointers
	movq	%rsi, %rax       # rax = x
	movq	%rdx, %rbx       # rbx = y

	# Main loop: process one element at a time for simplicity
	# For a more optimized version, we could process 2 or 4 at a time
	# Let's do a 2x unroll for moderate optimization

	# Align to process pairs
.Lloop_start:
	cmpq	$0, %rcx
	je	.Ldone

	# Check if we can do at least 2
	cmpq	$2, %rcx
	jb	.Ltail

	# Process two elements
	movsd	(%rax), %xmm1
	movsd	(%rax, $8), %xmm2
	movsd	(%rbx), %xmm3
	movsd	(%rbx, $8), %xmm4
	mulsd	%xmm3, %xmm1
	mulsd	%xmm4, %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	addq	$16, %rax
	addq	$16, %rbx
	subq	$2, %rcx
	jmp	.Lloop_start

.Ltail:
	# Process remaining single element
	movsd	(%rax), %xmm1
	movsd	(%rbx), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0

.Ldone:
	ret
	.size dot, .-dot
