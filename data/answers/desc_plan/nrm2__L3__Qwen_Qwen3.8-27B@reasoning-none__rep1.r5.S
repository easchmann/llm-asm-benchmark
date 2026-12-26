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

	# Calculate remainder: n % 4
	movq    %rdi, %rax
	andq    $3, %rax              # %rax = n % 4

	# Save the remainder count for the tail loop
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

	# Adjust counter for the main loop
	# %rax still holds the original remainder (n % 4)
	subq    %rax, %rdi            # %rdi = n - (n%4), which is a multiple of 4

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

	# Extract low 128 bits: [a+b, b+a] -> %xmm2
	vextractf128 $0, %ymm1, %xmm2
	# Extract high 128 bits: [c+d, d+c] -> %xmm3
	vextractf128 $1, %ymm1, %xmm3

	# Sum the two partial sums: (a+b) + (c+d)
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
