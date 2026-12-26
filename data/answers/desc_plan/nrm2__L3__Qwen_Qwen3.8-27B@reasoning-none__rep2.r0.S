	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# Arguments:
	#   rdi = n (long)
	#   rsi = x (const double *)
	# Return: xmm0 = sqrt(sum of squares)

	# Initialize accumulator to 0.0
	xorps	%xmm0, %xmm0

	# Set up loop counter and pointer
	movq	%rdi, %rax
	# rsi already points to x

	# Check if we have at least 2 elements for vector loop
	cmpq	$2, %rax
	jl	.Ltail

.Lvector_loop:
	# Load 2 doubles (128 bits)
	movupd	(%rsi), %xmm1

	# Square both elements: xmm1 = xmm1 * xmm1
	vmulpd	%xmm1, %xmm1, %xmm1

	# Extract the high double into xmm2
	# xmm2 = high 64 bits of xmm1
	# xmm1 still has low 64 bits (and high bits too, but addsd only uses low)
	movhlps	%xmm1, %xmm2

	# Add low double to accumulator
	addsd	%xmm1, %xmm0

	# Add high double to accumulator
	addsd	%xmm2, %xmm0

	# Update pointer and counter
	addq	$16, %rsi
	subq	$2, %rax

	# Loop while we have at least 2 more elements
	cmpq	$2, %rax
	jge	.Lvector_loop

.Ltail:
	# Handle remaining 0 or 1 elements
	cmpq	$1, %rax
	je	.Ltail_one
	jmp	.Lend_loop

.Ltail_one:
	# Load one double
	movsd	(%rsi), %xmm1

	# Square it
	mulsd	%xmm1, %xmm1

	# Add to accumulator
	addsd	%xmm1, %xmm0

.Lend_loop:
	# Compute square root
	sqrtsd	%xmm0, %xmm0

	ret

	.size nrm2, .-nrm2
