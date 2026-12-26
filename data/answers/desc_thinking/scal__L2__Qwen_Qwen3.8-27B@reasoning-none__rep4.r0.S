	.text
	.globl scal
	.type scal, @function

scal:
	# rdi = n (long)
	# xmm0 = a (double)
	# rsi = x (double *)
	#
	# x[i] = a * x[i] for i = 0, ..., n-1

	# Save n in rcx
	movq	%rdi, %rcx

	# Save the scalar 'a' to memory for repeated use
	# Use the red zone (leaf function, no pushes)
	movsd	%xmm0, -8(%rsp)

	# Set up loop
	movq	$0, %rdx

.Lscal_loop:
	cmpq	%rdx, %rcx
	jge	.Lscal_done

	# Load x[rdx], multiply by a, store back
	leaq	(%rsi, %rdx, 8), %rax
	movsd	(%rax), %xmm1
	mulsd	-8(%rsp), %xmm1
	movsd	%xmm1, (%rax)

	incq	%rdx
	jmp	.Lscal_loop

.Lscal_done:
	ret

	.size scal, .-scal
