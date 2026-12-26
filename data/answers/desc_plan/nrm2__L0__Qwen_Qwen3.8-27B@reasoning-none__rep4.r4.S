	.text
	.globl nrm2
	.type nrm2, @function

nrm2:
	# Arguments:
	#   rdi = n
	#   rsi = x
	# Return:
	#   xmm0 = result
	#
	# We use only caller-saved registers to avoid save/restore overhead.
	# rcx: pointer to current element in x
	# rdx: loop counter (number of pairs to process)
	# r8b: parity flag (1 if n is odd)
	# xmm0: accumulator (sum of squares)
	# xmm1: scratch for vector/scalar operations

	movq	%rsi, %rcx        # rcx = x pointer
	movq	%rdi, %rdx        # rdx = n

	# Check if n is odd
	testq	$1, %rdx
	seto	%r8b              # r8b = 1 if n is odd, else 0

	# Initialize accumulator to 0.0
	xorpd	%xmm0, %xmm0

	# Shift n down by 1 to get number of 2-double chunks
	shrq	$1, %rdx          # rdx = n / 2

.Lvector_loop:
	testq	$0, %rdx
	jz	.Ltail_check

	movupd	%xmm1, (%rcx)   # Load 2 doubles: xmm1 = {x[i], x[i+1]}
	mulpd	%xmm1, %xmm1    # Square each: xmm1 = {x[i]^2, x[i+1]^2}
	addpd	%xmm1, %xmm0    # Add to accumulator
	addq	$16, %rcx        # Advance pointer by 16 bytes (2 * 8)
	decq	%rdx             # Decrement counter
	jmp	.Lvector_loop

.Ltail_check:
	# If n was odd, process the last remaining element
	testb	%r8b, %r8b
	jz	.Ldone

	movsd	%xmm1, (%rcx)   # Load last double: xmm1 = {x[n-1], ?}
	mulsd	%xmm1, %xmm1    # Square it: xmm1 = {x[n-1]^2, ?}
	addsd	%xmm1, %xmm0    # Add low double to accumulator

.Ldone:
	sqrtsd	%xmm0, %xmm0  # Take square root of sum of squares
	ret

	.size nrm2, .-nrm2
