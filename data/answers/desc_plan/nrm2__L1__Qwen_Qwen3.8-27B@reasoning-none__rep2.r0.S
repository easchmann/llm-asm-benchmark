	.section .text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# n is in %rdi, x pointer is in %rsi
	# %xmm0 will hold the scalar accumulator (starts at 0)
	
	# Initialize scalar accumulator to 0
	vxorpd	%xmm0, %xmm0, %xmm0

	# Check if n < 4
	cmp	$4, %rdi
	jl	scalar_loop

	# n >= 4
	# Save original n temporarily? We'll compute k = n/4 and rem = n%4
	# Use %rax for k (n/4), %rcx for rem (n%4)
	mov	%rdi, %rax
	shr	$2, %rax          # rax = n / 4
	mov	%rdi, %rcx
	and	$3, %rcx          # rcx = n % 4

	# Set up vector accumulator %ymm1 = 0
	vxorpd	%ymm1, %ymm1, %ymm1

	# Vector loop: process 4 doubles per iteration
	# %rax = number of iterations (k)
	# %rsi = pointer to current element
	vec_loop:
	vmovupd	%ymm2, (%rsi)       # Load 4 doubles from x[i..i+3]
	vmulpd	%ymm3, %ymm2, %ymm2  # Square each element
	vaddpd	%ymm1, %ymm1, %ymm3  # Add to vector accumulator
	add	$32, %rsi              # Advance pointer by 32 bytes (4 doubles)
	dec	%rax                   # Decrement counter
	jnz	vec_loop

	# Reduce %ymm1 to scalar and add to %xmm0
	# %ymm1 contains [s0, s1, s2, s3]
	# Extract high 128 bits into %xmm2
	vextractf128	%xmm2, %ymm1, 1
	# %xmm2 contains [s2, s3], lower 128 bits of %ymm1 is in %xmm1? 
	# Wait, %ymm1's low 128 is in %xmm1 register after vextractf128? No.
	# vextractf128 puts the high part into the destination xmm.
	# The low part remains in the low part of the ymm register.
	# But we need both parts as separate xmm registers.
	# Let's do:
	#   vmovdqa %xmm2, %xmm2  (no-op, but let's be clear)
	# Actually, after vextractf128 %xmm2, %ymm1, 1:
	#   %xmm2 = high 128 bits of %ymm1 = [s2, s3]
	#   %xmm1 (low 128 of %ymm1) = [s0, s1]
	# Now add them: %xmm3 = %xmm1 + %xmm2 = [s0+s2, s1+s3]
	vaddpd	%xmm3, %xmm1, %xmm2
	# Now %xmm3 = [s0+s2, s1+s3]
	# Add s0+s2 to %xmm0
	vaddsd	%xmm0, %xmm0, %xmm3
	# Add s1+s3 to %xmm0: need to get the second double from %xmm3
	# Use vmovhlps to swap, or just use vpermilpd
	# Let's use vshufpd to extract the high double
	# Simpler: vextractf128 isn't needed. Use vmovhlps
	vmovhlps	%xmm4, %xmm3     # %xmm4 gets the second double (s1+s3)
	vaddsd	%xmm0, %xmm0, %xmm4

	# Now handle the remainder
	mov	%rcx, %rdi           # %rdi = number of remaining elements (1, 2, or 3)
	jmp	scalar_loop

scalar_loop:
	# %rdi = number of remaining elements
	# %rsi = pointer to current element
	# %xmm0 = current sum
	# Loop while %rdi > 0
	jmp	end_scalar           # Actually, we need a loop check
	# Let's restructure: use a proper loop
	# We'll use %rdi as the counter
	cmp	$0, %rdi
	jle	end_scalar
	s_loop:
	vloadsd	%xmm5, (%rsi)     # Load one double
	vmulpd	%xmm6, %xmm5, %xmm5 # Square it
	vaddsd	%xmm0, %xmm0, %xmm6 # Add to sum
	add	$8, %rsi               # Advance pointer
	dec	%rdi                   # Decrement counter
	jnz	s_loop

end_scalar:
	# Compute square root
	vsqrtsd	%xmm0, %xmm0, %xmm0
	ret

	.size nrm2, .-nrm2
