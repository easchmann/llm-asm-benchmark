	.text
	.globl scal
	.type scal, @function

scal:
	# System V calling convention:
	# %rdi = n (long)
	# %xmm0 = a (double)
	# %rsi = x (double *)

	# Compute end pointer: x + n * 8
	leaq (%rsi, %rdi, 8), %rdx  # rdx = x + n*8 (end pointer)

	# %rsi = current pointer to x[i]
	# %rdx = end pointer
	# %xmm0 = a

.Lloop:
	# Load x[i]
	movsd (%rsi), %xmm1

	# Multiply by a (xmm0)
	mulsd %xmm0, %xmm1

	# Store back
	movsd %xmm1, (%rsi)

	# Advance pointer by 8
	addq $8, %rsi

	# Check if we've reached the end
	cmpq %rdx, %rsi
	jne .Lloop

	# We're done
	ret

	.size scal, .-scal
