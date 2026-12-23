	.text
	.globl dot
	.type dot, @function

dot:
	# System V calling convention:
	# %rdi = n
	# %rsi = x (pointer to double array)
	# %rdx = y (pointer to double array)
	# Return value in %xmm0 (for double)

	# Save callee-saved registers we will use: %r12, %r13, %r14, %r15
	# Actually, let's think about what we need.
	# We need to iterate. We can use %rcx as loop counter since it's caller-saved? 
	# No, we should save what we use. Let's use simple approach.
	# Actually, let's just use a simple loop. For simplicity and correctness,
	# we'll do a basic loop with scalar or vector ops.

	# Let's save registers we'll clobber:
	# We'll use %r12 = n, %r13 = x, %r14 = y
	# And we'll accumulate in %xmm0 (but we need to be careful since we multiply)

	pushq   %r12
	pushq   %r13
	pushq   %r14

	movq    %rdi, %r12
	movq    %rsi, %r13
	movq    %rdx, %r14

	# Initialize sum to 0.0
	movsd   $0.0, %xmm0

	# Loop: for i = 0; i < n; i++
	movq    $0, %rcx

.LoopStart:
	cmpq    %rcx, %r12
	jge     .LoopEnd

	# Load x[i] and y[i]
	# x[i] is at r13 + rcx*8
	# y[i] is at r14 + rcx*8

	movsd   (%r13, %rcx, 8), %xmm1
	movsd   (%r14, %rcx, 8), %xmm2

	# Multiply
	mulsd   %xmm2, %xmm1

	# Add to sum
	addsd   %xmm1, %xmm0

	# Increment i
	incq    %rcx

	jmp     .LoopStart

.LoopEnd:
	popq    %r14
	popq    %r13
	popq    %r12

	# Return in %xmm0
	ret
	.size dot, .-dot
