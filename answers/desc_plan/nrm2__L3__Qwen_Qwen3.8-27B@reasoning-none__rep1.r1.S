	.text
	.globl nrm2
	.p2align 4

nrm2:
	# Arguments:
	#   %rdi = n
	#   %rsi = x
	# Returns:
	#   %xmm0 = sqrt(sum(x[i]^2))

	# Initialize accumulator to 0.0
	vxorpd  %xmm0, %xmm0, %xmm0

	# Handle n == 0 (though spec says n >= 1)
	cmpq    $0, %rdi
	jle     .L_done

	# Calculate remainder for vectorization (4 doubles per 256-bit op)
	movq    %rdi, %rcx
	andq    $3, %rcx          # %rcx = n % 4

	# Process the first 'rcx' elements scalarly to align the count
	# We keep %rdi as is for now, or adjust it after.
	# Let's adjust %rdi to be the count for the vector loop immediately.
	# vector_count = n - (n % 4)
	movq    %rdi, %r8         # Save n in caller-saved r8
	subq    %rcx, %r8         # %r8 = n - (n % 4)

	# Tail loop for the remainder
	testq   %rcx, %rcx
	jz      .L_main_loop

.L_tail:
	movsd   (%rsi), %xmm1
	mulsd   %xmm1, %xmm1
	addsd   %xmm1, %xmm0
	addq    $8, %rsi
	decq    %rcx
	jnz     .L_tail

	# Now %rsi points to the start of the vectorized part
	# %r8 contains the number of elements to process in the vector loop
	# Move vector count to %rdi for loop control
	movq    %r8, %rdi

.L_main_loop:
	# Check if we have at least 4 elements
	cmpq    $4, %rdi
	jl      .L_done

.L_vector_loop:
	# Load 4 doubles from memory
	vmovups (%rsi), %ymm0

	# Square each element
	vmulpd  %ymm0, %ymm0, %ymm1

	# Horizontal sum of the 4 squares in %ymm1
	# %ymm1 = [a, b, c, d]
	
	# Swap lanes to allow pairing: [b, a, d, c]
	# 0x01 in permilpd:
	# Bit 0-1: src for lane 0 -> 1
	# Bit 2-3: src for lane 1 -> 0
	# Bit 4-5: src for lane 2 -> 3
	# Bit 6-7: src for lane 3 -> 2
	vpermilpd $0x01, %ymm1, %ymm2

	# Add paired elements: [a+b, a+b, c+d, c+d]
	vaddpd  %ymm2, %ymm1, %ymm1

	# Extract high and low 128-bit parts
	# %xmm2 = low 128 bits of %ymm1 = [a+b, a+b]
	# %xmm3 = high 128 bits of %ymm1 = [c+d, c+d]
	vextractf128 $0, %ymm1, %xmm2
	vextractf128 $1, %ymm1, %xmm3

	# Add the two partial sums
	# We only care about the low double of the result
	vaddsd  %xmm3, %xmm2, %xmm2

	# Add to accumulator
	vaddsd  %xmm2, %xmm0, %xmm0

	# Update pointer and counter
	addq    $32, %rsi         # 4 doubles * 8 bytes
	subq    $4, %rdi          # Processed 4 elements

	cmpq    $4, %rdi
	jge     .L_vector_loop

.L_done:
	# Calculate square root
	vsqrtsd %xmm0, %xmm0, %xmm0

	# Return
	ret

	.section .note.GNU-stack,"",@progbits
