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
	# Extract low and high 128-bit halves
	vextractf128	%xmm2, %ymm1, $0   # xmm2 = [s0, s1]
	vextractf128	%xmm3, %ymm1, $1   # xmm3 = [s2, s3]

	# Add the two halves: xmm2 = [s0+s2, s1+s3]
	vaddpd	%xmm2, %xmm2, %xmm3

	# Now add both doubles in xmm2 to xmm0
	# Add the low double (s0+s2)
	vaddsd	%xmm0, %xmm0, %xmm2
	# Add the high double (s1+s3)
	vextractf128	%xmm3, %ymm1, $1   # Re-extract high part
	vpermilpd	%xmm4, %xmm2, %xmm2, $1  # Swap to get [s1+s3, s0+s2]
	vaddsd	%xmm0, %xmm0, %xmm4

	# Now handle the remainder
	mov	%rcx, %rdi           # %rdi = number of remaining elements (0, 1, 2, or 3)

scalar_loop:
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
