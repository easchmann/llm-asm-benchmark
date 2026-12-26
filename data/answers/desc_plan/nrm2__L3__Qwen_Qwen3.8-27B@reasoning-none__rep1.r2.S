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

	# Handle n <= 0
	cmpq    $0, %rdi
	jle     .L_done

	# Calculate remainder for vectorization (4 doubles per 256-bit op)
	movq    %rdi, %rcx
	andq    $3, %rcx              # %rcx = n % 4

	# Process the first 'rcx' elements scalarly
	testq   %rcx, %rcx
	jz      .L_main_loop

.L_tail:
	movsd   (%rsi), %xmm1
	mulsd   %xmm1, %xmm1, %xmm1
	addsd   %xmm1, %xmm0
	addq    $8, %rsi
	decq    %rcx
	jnz     .L_tail

	# Adjust counter for the main loop: %rdi = n - (n % 4)
	subq    %rcx, %rdi            # %rcx was overwritten by tail loop, but we need original remainder
	# Wait, %rcx is now 0 after the tail loop. We lost the remainder value.
	# Let's fix: Save remainder before tail loop.
	# Actually, we can just set %rdi to (original_n - original_remainder)
	# Let's redo the tail section properly.

	# --- Revised Tail Section ---
	# We need to be careful. Let's restart the logic slightly.
	# At entry: %rdi = n, %rsi = x
	# rem = n % 4
	# Process rem elements.
	# Then loop over n - rem elements in chunks of 4.

	# Let's re-initialize and do it right.
	vxorpd  %xmm0, %xmm0, %xmm0
	cmpq    $0, %rdi
	jle     .L_done

	movq    %rdi, %rcx
	andq    $3, %rcx              # %rcx = n % 4
	movq    %rcx, %r8             # Save remainder in %r8

	# Process tail
	testq   %rcx, %rcx
	jz      .L_main_loop

.L_tail_loop:
	movsd   (%rsi), %xmm1
	mulsd   %xmm1, %xmm1, %xmm1
	addsd   %xmm1, %xmm0
	addq    $8, %rsi
	decq    %rcx
	jnz     .L_tail_loop

	# %rsi now points to x[rem]
	# %rdi still has original n. We need to process n - rem elements.
	# Since rem is in %r8, we can compute:
	subq    %r8, %rdi             # %rdi = n - (n % 4)

.L_main_loop:
	cmpq    $4, %rdi
	jl      .L_done

.L_vector_loop:
	# Load 4 doubles
	vmovups (%rsi), %ymm0

	# Square each element
	vmulpd  %ymm0, %ymm0, %ymm1

	# Horizontal sum of 4 doubles in %ymm1
	# ymm1 = [a, b, c, d]

	# vpermilpd $0x01 swaps lane 0<->1 and 2<->3
	# Result in %ymm2: [b, a, d, c]
	vpermilpd $0x01, %ymm1, %ymm2

	# Add: [a+b, a+b, c+d, c+d]
	vaddpd  %ymm2, %ymm1, %ymm1

	# Extract low 128 bits: [a+b, a+b] -> %xmm2
	vextractf128 $0, %ymm1, %xmm2
	# Extract high 128 bits: [c+d, c+d] -> %xmm3
	vextractf128 $1, %ymm1, %xmm3

	# Sum the two partial sums: (a+b) + (c+d)
	# Use vaddsd to add the low double of each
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
