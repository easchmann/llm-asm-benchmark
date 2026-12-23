	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# rdi = n, rsi = x
	# Check if n is odd
	movq	%rdi, %rbx
	testq	$1, %rbx
	seto	%al

	# Initialize accumulator to 0.0
	xorpd	%xmm0, %xmm0

	# Set up vector loop
	movq	%rsi, %rcx       # rcx = x (vector pointer)
	shrq	$1, %rbx         # rbx = n / 2 (number of vector iterations)

	cmpq	$0, %rbx
	je	.Ltail_check

.Lvector_loop:
	movupd	%xmm1, (%rcx)   # Load 2 doubles (unaligned OK)
	mulpd	%xmm1, %xmm1     # Square both
	addpd	%xmm0, %xmm1     # Add to accumulator
	addq	$16, %rcx          # Advance pointer by 16 bytes
	decq	%rbx
	jnz	.Lvector_loop

.Ltail_check:
	# Check if we need to process the tail (odd n)
	testb	%al, %al
	jz	.Ldone_tail

	# Process one more element
	movsd	%xmm1, (%rcx)     # Load one double
	mulsd	%xmm1, %xmm1       # Square it
	addsd	%xmm0, %xmm1       # Add to accumulator (low double)

.Ldone_tail:
	# Take square root
	sqrtsd	%xmm0, %xmm0

	# Return in xmm0
	ret

	.size nrm2, .-nrm2
