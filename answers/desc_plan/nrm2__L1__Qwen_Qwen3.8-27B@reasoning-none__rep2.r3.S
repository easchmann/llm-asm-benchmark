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
	# Compute k = n/4 and rem = n%4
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
	# Get low 128 bits into %xmm1
	vextractf128	%xmm1, %ymm1, $0
	# Get high 128 bits into %xmm2
	vextractf128	%xmm2, %ymm1, $1
	# Now: %xmm1 = [s0, s1], %xmm2 = [s2, s3]
	# Add: %xmm1 = [s0+s2, s1+s3]
	vaddpd	%xmm1, %xmm1, %xmm2
	# Get the second double from %xmm1 (s1+s3)
	# Use vmovhlps: destination gets the high qword of the source
	vmovhlps	%xmm3, %xmm1, %xmm1
	# Now %xmm3 has s1+s3 in its low qword
	# Add s0+s2 (low qword of %xmm1) to %xmm0
	vaddsd	%xmm0, %xmm0, %xmm1
	# Add s1+s3 (low qword of %xmm3) to %xmm0
	vaddsd	%xmm0, %xmm0, %xmm3

	# Now handle the remainder
	mov	%rcx, %rdi           # %rdi = number of remaining elements (0, 1, 2, or 3)
	cmp	$0, %rdi
	jle	end_scalar

scalar_loop:
	# %rdi = number of remaining elements
	# %rsi = pointer to current element
	# %xmm0 = current sum
	# Loop while %rdi > 0
	cmp	$0, %rdi
	jle	end_scalar
	s_loop:
	vmovsd	%xmm5, (%rsi)      # Load one double
	vmulpd	%xmm6, %xmm5, %xmm5 # Square it
	vaddsd	%xmm0, %xmm0, %xmm6 # Add to sum
	add	$8, %rsi              # Advance pointer
	dec	%rdi                  # Decrement counter
	jnz	s_loop

end_scalar:
	# Compute square root
	vsqrtsd	%xmm0, %xmm0, %xmm0
	ret

	.size nrm2, .-nrm2
