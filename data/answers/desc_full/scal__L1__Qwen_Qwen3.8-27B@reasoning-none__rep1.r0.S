	.text
	.globl scal
	.type scal, @function

scal:
	# System V calling convention:
	# %rdi = n (long)
	# %xmm0 = a (double)
	# %rsi = x (double *)

	movq %rdi, %rcx       # rcx = n (loop counter / end)
	# We'll use a pointer %rdx to track current position, starting at x (%rsi)
	# and ending at x + n*8.

	# Compute end pointer: x + n * 8
	leaq 0(%, %rdi, 8), %rdx  # rdx = x + n*8 (end pointer)

	# Copy a into xmm0 (it's already in xmm0 per calling convention,
	# but let's make sure we preserve it or just use it directly).
	# xmm0 = a

	# We need to be careful: xmm0 holds 'a'. We'll multiply each element by it.

	# Let's set up a loop using pointer arithmetic.
	# %rsi = current pointer to x[i]
	# %rdx = end pointer
	# %rcx = n (we might not need it if we use pointer comparison)

	movq %rsi, %rax       # rax = current pointer (start at x)

.Lloop:
	# Load x[i]
	movsd (%rax), %xmm1

	# Multiply by a (xmm0)
	mulsd %xmm0, %xmm1

	# Store back
	movsd %xmm1, (%rax)

	# Advance pointer by 8
	addq $8, %rax

	# Check if we've reached the end
	cmpq %rdx, %rax
	jne .Lloop

	# We're done
	ret

	.size scal, .-scal
