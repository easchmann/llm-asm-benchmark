	.text
	.globl dot
	.type dot, @function
dot:
	# System V AMD64 ABI:
	#   %rdi = n
	#   %rsi = x
	#   %rdx = y
	# Return in %xmm0

	# Save callee-saved registers we will modify
	pushq	%rbx
	pushq	%rcx

	movq	%rdi, %rcx		# %rcx = n (loop counter)
	movq	%rsi, %rax		# %rax = x pointer
	movq	%rdx, %rbx		# %rbx = y pointer

	pxor	%xmm0, %xmm0		# %xmm0 = 0.0 (accumulator)

.Ldot_loop:
	movsd	(%rax), %xmm1
	lea	8(%rax), %rax
	movsd	(%rbx), %xmm2
	lea	8(%rbx), %rbx
	mulsd	%xmm2, %xmm1
	addsd	%xmm1, %xmm0
	dec	%rcx
	jnz	.Ldot_loop

	# Restore callee-saved registers
	popq	%rcx
	popq	%rbx

	ret

	.size dot, .-dot
