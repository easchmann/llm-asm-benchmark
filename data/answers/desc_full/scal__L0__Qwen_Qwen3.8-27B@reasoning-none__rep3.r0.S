	.text
	.globl scal
	.type scal, @function
scal:
	# System V ABI:
	#   rdi = n
	#   rsi = a (double, passed in memory? No, doubles are passed in xmm0)
	#   Actually for System V AMD64 ABI:
	#   - Integer arguments: rdi, rsi, rdx, rcx, r8, r9
	#   - Floating point arguments: xmm0, xmm1, xmm2, ...
	#
	# void scal(long n, double a, double *x)
	#   n is in rdi
	#   a is in xmm0
	#   x is in rdx

	# Save the multiplier a in a register that we'll use throughout
	# xmm0 contains 'a'

	movq    %rdi, %r8      # r8 = n (loop count)
	# rdx = pointer to x

	# We need to handle the case where n could be large.
	# Let's use a loop with SSE2.

	# Save n in rcx for loop counter
	movq    %rdi, %rcx     # rcx = n (loop counter)

	# If n == 0, just return (though problem says n >= 1)
	testq   %rcx, %rcx
	jle     .Ldone

	# rdx = pointer to x
	# xmm0 = a

.Lloop:
	# Load x[i] from [rdx]
	# Store result back to [rdx]
	# Multiply a * x[i]

	movsd   (%rdx), %xmm1     # xmm1 = x[i]
	mulsd   %xmm0, %xmm1      # xmm1 = a * x[i]
	movsd   %xmm1, (%rdx)     # x[i] = a * x[i]

	addq    $8, %rdx          # rdx += 8
	decq    %rcx              # rcx--
	jne     .Lloop

.Ldone:
	ret

	.size scal, .-scal
	.section .note.GNU-stack,"",@progbits
