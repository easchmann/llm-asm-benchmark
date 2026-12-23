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
	vextractf128 %xmm1, %ymm0, $1
	# xmm0 = [a, b], xmm1 = [c, d]

	# Add corresponding elements
	vaddpd %xmm0, %xmm0, %xmm1
	# xmm0 = [a+c, b+d]

	# Now reduce xmm0 = [p, q] to p+q
	# Move high 64 bits of xmm0 to low 64 bits of xmm1
	unpckhpd %xmm0, %xmm1
	# xmm1 = [q, q], xmm0 = [p, q]
	# Use the low 64 bits: p and q
	movlpd %xmm2, %xmm0
	movlpd %xmm2, %xmm1
	# Actually, let's use a simpler approach:
	# We have xmm0 = [p, q]
	# We can use:
	#   movhpd %xmm1, %xmm0  -> not available for xmm0 to xmm0
	# Instead:
	#   Let's re-extract:
	# We want to add the two doubles in xmm0.

	# Alternative: use vshufpd to create a vector with [p, p] and [q, q]? No.
	# Simpler:
	#   Let xmm0 = [p, q]
	#   We can do:
	#     movhpd %xmm1, %xmm0   ; This doesn't work
	#   Actually, the correct instruction is:
	#     We can use:
	#       vextractf128 doesn't help here.
	#   Let's use:
	#     movhpd %xmm1, %xmm0 is not valid.
	#   Instead:
	#     Let's just load the high part:
	#     We can do:
	#       movhpd %xmm1, %xmm0   ; still not valid

	# OK, let's use a different approach:
	#   We have xmm0 = [p, q]
	#   We can create a permutation:
	#   But simpler: just use two scalar loads? No.
	#   Actually, we can do:
	#     Let's use:
	#       unpckhpd %xmm0, %xmm1  ; xmm1 = [q, q]
	#       Then we have xmm0 = [p, q] and xmm1 = [q, q]
	#       We want p + q.
	#       We can do:
	#         addsd %xmm1, %xmm0   ; adds low 64 bits: p + q
	#   But wait: after unpckhpd, xmm1 = [q, q]. The low 64 bits of xmm1 are q.
	#   So addsd %xmm1, %xmm0 adds low(q) to low(p) = p + q. Correct.

	# Let me redo this section properly:
	# After vaddpd %xmm0, %xmm0, %xmm1:
	#   xmm0 = [a+c, b+d] = [p, q]

	# Step 1: Get the high element into a register where we can use it
	unpckhpd %xmm0, %xmm1
	# xmm1 = [q, q]
	# Now xmm0 = [p, q], xmm1 = [q, q]

	# Add the low 64 bits: p (from xmm0) + q (from xmm1)
	addsd %xmm1, %xmm0
	# xmm0 = p + q = (a+c) + (b+d) = a+b+c+d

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
	mulsd %xmm1, %xmm2
	addsd %xmm1, %xmm0

	addq $8, %r8
	addq $8, %r9

	# Element 1
	movsd %xmm1, (%r8)
	movsd %xmm2, (%r9)
	mulsd %xmm1, %xmm2
	addsd %xmm1, %xmm0

	addq $8, %r8
	addq $8, %r9

	# Element 2
	movsd %xmm1, (%r8)
	movsd %xmm2, (%r9)
	mulsd %xmm1, %xmm2
	addsd %xmm1, %xmm0

	jmp .Lreturn

.Ltail_2:
	cmpq $2, %rdi
	jl .Ltail_1

	# Process 2 elements
	# Element 0
	movsd %xmm1, (%r8)
	movsd %xmm2, (%r9)
	mulsd %xmm1, %xmm2
	addsd %xmm1, %xmm0

	addq $8, %r8
	addq $8, %r9

	# Element 1
	movsd %xmm1, (%r8)
	movsd %xmm2, (%r9)
	mulsd %xmm1, %xmm2
	addsd %xmm1, %xmm0

	jmp .Lreturn

.Ltail_1:
	cmpq $1, %rdi
	jl .Lreturn

	# Process 1 element
	movsd %xmm1, (%r8)
	movsd %xmm2, (%r9)
	mulsd %xmm1, %xmm2
	addsd %xmm1, %xmm0

.Lreturn:
	ret

.Lreturn_zero:
	vxorps %xmm0, %xmm0, %xmm0
	ret
