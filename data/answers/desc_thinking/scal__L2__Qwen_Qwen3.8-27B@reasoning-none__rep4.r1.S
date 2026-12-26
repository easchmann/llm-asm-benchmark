	.text
	.globl scal
	.type scal, @function

scal:
	# rdi = n (long)
	# xmm0 = a (double)
	# rsi = x (double *)
	#
	# x[i] = a * x[i] for i = 0, ..., n-1

	# If n is 0, return immediately (though problem states n >= 1)
	movq	%rdi, %rcx          # rcx = n
	testq	%rcx, %rcx
	jle	.Lscal_done

	# Save the scalar 'a' in xmm1 for repeated use
	movsd	%xmm0, %xmm1

	# Set up loop
	movq	$0, %rdx            # index = 0

.Lscal_loop:
	cmpq	%rdx, %rcx
	jge	.Lscal_done

	# Load x[rdx], multiply by a, store back
	leaq	(%rsi, %rdx, 8), %rax
	movsd	(%rax), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, (%rax)

	incq	%rdx
	jmp	.Lscal_loop

.Lscal_done:
	ret

	.size scal, .-scal
