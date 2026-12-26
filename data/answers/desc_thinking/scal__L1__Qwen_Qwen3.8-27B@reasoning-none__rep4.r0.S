	.text
	.globl scal
	.type scal, @function
scal:
	# void scal(long n, double a, double *x)
	# System V ABI:
	#   %rdi = n
	#   %xmm0 = a
	#   %rsi = x
	#   %rdx = unused (reserved for future)
	
	# Check if n == 0 (though spec says n >= 1, be safe)
	cmpq $0, %rdi
	je .Ldone

	# Save a in xmm0, we'll use it throughout
	movsd %xmm0, %xmm1  # save a in xmm1

	# We'll loop through the array
	# Use a loop counter in %rdx
	movq %rdi, %rdx     # rdx = n (counter)

.Lloop:
	# Load x[i] from memory
	# %rsi points to current element
	movsd (%rsi), %xmm2   # xmm2 = x[i]

	# Multiply
	mulsd %xmm1, %xmm2    # xmm2 = a * x[i]

	# Store back
	movsd %xmm2, (%rsi)   # x[i] = a * x[i]

	# Advance pointer
	addq $8, %rsi

	# Decrement counter
	decq %rdx
	jnz .Lloop

.Ldone:
	ret

	.size scal, .-scal
	.section .note.GNU-stack,"",@progbits
