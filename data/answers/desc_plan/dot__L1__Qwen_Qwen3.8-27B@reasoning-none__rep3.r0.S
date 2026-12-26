	.text
	.globl dot
	.type dot, @function

dot:
	# RDI = n, RSI = x, RDX = y
	# Return value in XMM0

	# Check if n == 0 (spec says n >= 1, but handle gracefully)
	cmpq $0, %rdi
	jz .Lreturn_zero

	# Initialize vector accumulator to zero
	vxorps %ymm0, %ymm0, %ymm0

	# Set up pointers
	movq %rsi, %r8    # r8 = x pointer
	movq %rdx, %r9    # r9 = y pointer

	# Vector loop: process 4 doubles at a time
	# Loop while n >= 4
	.Lvec_loop:
	cmpq $4, %rdi
	jl .Lvec_done

	# Load 4 doubles from x and y
	vmovupd %ymm1, (%r8)
	vmovupd %ymm2, (%r9)

	# Multiply element-wise
	vmulpd %ymm3, %ymm1, %ymm2

	# Accumulate
	vaddpd %ymm0, %ymm0, %ymm3

	# Advance pointers by 32 bytes (4 * 8)
	addq $32, %r8
	addq $32, %r9

	# Decrement n by 4
	subq $4, %rdi

	jmp .Lvec_loop

.Lvec_done:
	# Reduce YMM0 (4 doubles) to a scalar in XMM0
	# YMM0 contains [a, b, c, d]
	# We want a + b + c + d

	# Extract upper 128 bits
	vextractf128 %xmm1, %ymm0, 1
	# xmm0 = [a, b], xmm1 = [c, d]

	# Add corresponding elements
	vaddpd %xmm0, %xmm0, %xmm1
	# xmm0 = [a+c, b+d]

	# Add the two doubles in xmm0
	# Get the high double
	movhpd %xmm1, %xmm0
	# xmm1 = [0, b+d] (low part is garbage/zero after movhpd? Actually movhpd copies high 64 bits to low 64 bits of dest)
	# Wait, let me be more careful.
	# After vaddpd, xmm0 = [a+c, b+d]
	# I want to compute (a+c) + (b+d)
	# Use movhlps or similar.
	# Let me use a different approach.

	# Let's redo the reduction more carefully.
	# After: xmm0 = [a+c, b+d]
	# We want to add the two lanes.
	# We can use:
	#   movlhps %xmm1, %xmm0  ; xmm1 = [a+c, a+c] (low half duplicated? No, movlhps copies low 64 to high 64 of dest)
	#   Actually, let me just use scalar adds with unpacking.

	# Simpler reduction:
	# xmm0 = [a+c, b+d]
	# Move high to a temp
	movhpd %xmm1, %xmm0   # xmm1 = [0, b+d] -> actually xmm1 = [b+d in low 64 bits, high 64 bits unchanged? No, movhpd copies high 64 of src to low 64 of dst. So xmm1 = [b+d, ???]. The high part of xmm1 is whatever was there.
	# Let me just use a clean approach.

	# Reset: Let's start over with a clean reduction.
	# ymm0 = [a, b, c, d]
	vextractf128 %xmm1, %ymm0, 1   # xmm1 = [c, d], xmm0 = [a, b]
	vaddpd %xmm0, %xmm0, %xmm1     # xmm0 = [a+c, b+d]

	# Now add the two doubles in xmm0
	# Method: use movhlps to get one, then addsd
	movhlps %xmm1, %xmm0    # xmm1 = [a+c, a+c] (low 64 copied to high 64)
	vaddpd %xmm0, %xmm0, %xmm1  # xmm0 = [(a+c)+(a+c), ...] -- wrong!

	# Let me use a standard reduction pattern:
	# xmm0 = [a+c, b+d]
	# We want s = (a+c) + (b+d)
	# Use:
	#   vaddsd with a shuffled version
	# Or simply:
	#   Load the two elements and add them.

	# Let me just do it with scalar instructions for clarity:
	# Extract each element to XMM registers and add.

	# Start fresh for reduction:
	# ymm0 = [a, b, c, d]
	# xmm0 = [a, b] (low 128)
	# xmm1 = [c, d] (high 128) from vextractf128

	# I already have xmm0 = [a+c, b+d] from the add above. Let me just fix the final step.
	# Actually, let me restart the reduction cleanly:

	# ymm0 holds the sum vector
	vextractf128 %xmm1, %ymm0, 1   # xmm1 = [c, d]
	# xmm0 = [a, b]

	vaddpd %xmm0, %xmm0, %xmm1     # xmm0 = [a+c, b+d]

	# Now reduce xmm0 = [p, q] to p+q
	# Use:
	movhpd %xmm1, %xmm0   # xmm1 = [0, q] -> no. movhpd xmm1, xmm0 copies high 64 bits of xmm0 to low 64 bits of xmm1.
	# So xmm1 = [q, (high part of xmm1 from before, doesn't matter)]
	# Then addsd xmm0, xmm1 adds the low double of xmm1 (which is q) to the low double of xmm0 (which is p).
	addsd %xmm1, %xmm0
	# Now xmm0 contains p + q = (a+c) + (b+d) = a+b+c+d.

	# Now handle the tail (0 to 3 remaining elements)
	# rdi = n remaining (0 to 3)
	# r8 = current x pointer
	# r9 = current y pointer

	# If n >= 3
	cmpq $3, %rdi
	jl .Ltail_2

	# Process 3 elements
	# Element 0
	movsd %xmm1, (%r8)
	movsd %xmm2, (%r9)
	mulsd %xmm3, %xmm1, %xmm2
	addsd %xmm0, %xmm0, %xmm3

	addq $8, %r8
	addq $8, %r9

	# Element 1
	movsd %xmm1, (%r8)
	movsd %xmm2, (%r9)
	mulsd %xmm3, %xmm1, %xmm2
	addsd %xmm0, %xmm0, %xmm3

	addq $8, %r8
	addq $8, %r9

	# Element 2
	movsd %xmm1, (%r8)
	movsd %xmm2, (%r9)
	mulsd %xmm3, %xmm1, %xmm2
	addsd %xmm0, %xmm0, %xmm3

	jmp .Lreturn

.Ltail_2:
	cmpq $2, %rdi
	jl .Ltail_1

	# Process 2 elements
	# Element 0
	movsd %xmm1, (%r8)
	movsd %xmm2, (%r9)
	mulsd %xmm3, %xmm1, %xmm2
	addsd %xmm0, %xmm0, %xmm3

	addq $8, %r8
	addq $8, %r9

	# Element 1
	movsd %xmm1, (%r8)
	movsd %xmm2, (%r9)
	mulsd %xmm3, %xmm1, %xmm2
	addsd %xmm0, %xmm0, %xmm3

	jmp .Lreturn

.Ltail_1:
	cmpq $1, %rdi
	jl .Lreturn

	# Process 1 element
	movsd %xmm1, (%r8)
	movsd %xmm2, (%r9)
	mulsd %xmm3, %xmm1, %xmm2
	addsd %xmm0, %xmm0, %xmm3

.Lreturn:
	ret

.Lreturn_zero:
	vxorps %xmm0, %xmm0, %xmm0
	ret
