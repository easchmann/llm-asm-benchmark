	.text
	.globl nrm2
	.p2align 4

nrm2:
	# Arguments:
	#   %rdi = n
	#   %rsi = x
	# Returns:
	#   %xmm0 = sqrt(sum(x[i]^2))

	# Handle n <= 0
	cmpq    $0, %rdi
	jle     .L_done

	# Initialize accumulator to 0.0
	vxorpd  %xmm0, %xmm0, %xmm0

	# Calculate remainder for vectorization (4 doubles per 256-bit op)
	# We want to process the first (n % 4) elements scalarly so that
	# the remaining n' = n - (n % 4) elements can be processed in 4s.
	movq    %rdi, %rcx
	andq    $3, %rcx              # %rcx = n % 4

	# Process the first 'rcx' elements scalarly
	testq   %rcx, %rcx
	jz      .L_main_loop

.L_tail_loop:
	movsd   (%rsi), %xmm1
	mulsd   %xmm1, %xmm1          # %xmm1 = x[i]^2
	addsd   %xmm1, %xmm0          # %xmm0 += x[i]^2
	addq    $8, %rsi              # Advance pointer
	decq    %rcx
	jnz     .L_tail_loop

	# Adjust counter for the main loop: %rdi = n - (n % 4)
	movq    %rdi, %rdi            # No-op, just for clarity
	subq    %rcx, %rdi            # Wait, we decremented %rcx to 0 in the loop.
	# We need the original remainder. Let's re-calculate or save it.
	# Actually, let's just re-calculate: original_n = current %rdi + current %rcx? No.
	# Let's do it differently to avoid this bug.

	# Let's restart the logic cleanly in the code below.
	# The previous attempt had a bug where %rcx was consumed by the tail loop,
	# so we couldn't use it to adjust %rdi.

	# Correct Approach:
	# 1. Calculate remainder = n % 4
	# 2. Process remainder elements.
	# 3. Set remaining = n - remainder
	# 4. Process remaining elements in chunks of 4.

	# Let's rewrite the function logic properly.

nrm2:
	# Arguments:
	#   %rdi = n
	#   %rsi = x
	# Returns:
	#   %xmm0 = sqrt(sum(x[i]^2))

	# Handle n <= 0
	cmpq    $0, %rdi
	jle     .L_done

	# Initialize accumulator to 0.0
	vxorpd  %xmm0, %xmm0, %xmm0

	# Calculate remainder: n % 4
	movq    %rdi, %rax
	andq    $3, %rax              # %rax = n % 4

	# Save the remainder so we can adjust the main loop counter later
	movq    %rax, %rcx            # %rcx = remainder count for tail loop

	# Process the first 'rcx' elements scalarly
	testq   %rcx, %rcx
	jz      .L_main_loop

.L_tail_loop:
	movsd   (%rsi), %xmm1
	mulsd   %xmm1, %xmm1          # %xmm1 = x[i]^2
	addsd   %xmm1, %xmm0          # %xmm0 += x[i]^2
	addq    $8, %rsi              # Advance pointer
	decq    %rcx
	jnz     .L_tail_loop

	# Now %rcx is 0. We need to know how many elements are left.
	# Original n was in %rdi.
	# The number of elements processed in the tail was (original_n % 4).
	# Let's compute the number of elements for the main loop.
	# main_count = n - (n % 4)
	# We don't have (n%4) anymore, but we can just use the fact that
	# the pointer %rsi has advanced by (n%4)*8.
	# However, it's easier to just calculate main_count directly.
	# Let's re-fetch n? No, we modified %rdi? No, we only read %rdi.
	# We used %rax for remainder. %rdi is still original n.
	# main_count = n - remainder
	# But we lost 'remainder' in %rax? No, %rax is still remainder.
	# Wait, %rax was used for n%4.
	
	subq    %rax, %rdi            # %rdi = n - (n%4) = multiple of 4

.L_main_loop:
	# Loop while %rdi >= 4
	cmpq    $4, %rdi
	jl      .L_done

.L_vector_loop:
	# Load 4 doubles
	vmovups (%rsi), %ymm0

	# Square each element
	vmulpd  %ymm0, %ymm0, %ymm1

	# Horizontal sum of 4 doubles in %ymm1
	# ymm1 = [a, b, c, d]

	# Shuffle: [b, a, d, c]
	vpermilpd $0x01, %ymm1, %ymm2

	# Add: [a+b, b+a, c+d, d+c]
	vaddpd  %ymm2, %ymm1, %ymm1

	# Extract low 128 bits: [a+b, a+b] -> %xmm2
	vextractf128 $0, %ymm1, %xmm2
	# Extract high 128 bits: [c+d, c+d] -> %xmm3
	vextractf128 $1, %ymm1, %xmm3

	# Sum the two partial sums: (a+b) + (c+d)
	# Note: vaddsd adds low double of src to low double of dst
	vaddsd  %xmm3, %xmm2, %xmm2

	# Add to accumulator
	vaddsd  %xmm2, %xmm0, %xmm0

	# Update pointer and counter
	addq    $32, %rsi
	subq    $4, %rdi

	cmpq    $4, %rdi
	jge     .L_vector_loop

.L_done:
	vsqrtsd %xmm0, %xmm0, %xmm0
	ret

	.section .note.GNU-stack,"",@progbits
