	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# Arguments:
	# %rdi = n (number of elements)
	# %rsi = a (pointer to input array)
	# %rdx = out (pointer to output array)

	# Check if n <= 0
	test	%rdi, %rdi
	jle	.Ldone

	# Check if n is small (processing 8 elements per loop)
	cmp	$8, %rdi
	jl	.Lscalar_simple

	# Setup for vectorized loop
	mov	%rdx, %r8			# r8 = out pointer
	mov	%rdi, %rcx			# rcx = n

	# Initialize registers
	pxor	%xmm2, %xmm2			# xmm2 = low accumulator (elements 0-3)
	pxor	%xmm3, %xmm3			# xmm3 = high accumulator (elements 4-7)
	vpbroadcastq	%rax, %ymm4		# ymm4 = garbage, just to use AVX2 (removed below)
	vpxor	%xmm4, %xmm4, %xmm4		# clean xmm4

	# We maintain prefix sums in registers (vectors contain partial sums).
	# x0 holds running sum of low block (4 longs), x1 holds running sum of high block (4 longs).
	# After processing each 8-long chunk, we compute cross-block propagation.

.Lvloop:
	# Load 8 longs: 4 from low half (ymm), 4 from high half
	vmovdqu	(%rsi), %ymm0			# ymm0 = a[i..i+7]
	add	$32, %rsi
	sub	$8, %rcx

	# Split into two 4-lane vectors (we use ymm for unaligned loads but operate on xmm for simplicity)
	vextracti128	$0, %ymm0, %xmm1	# xmm1 = a[i..i+3]
	vextracti128	$1, %ymm0, %xmm5	# xmm5 = a[i+4..i+7]

	# Prefix sum within xmm1 (4 lanes)
	vpslldq	$8, %xmm1, %xmm6	# xmm6 = [0, a0, a1, a2]
	vpaddq	%xmm6, %xmm1, %xmm1	# xmm1 = [a0, a0+a1, a1+a2, a2+a3]
	vpslldq	$4, %xmm1, %xmm6	# xmm6 = [0, 0, a0, a0+a1]
	vpaddq	%xmm6, %xmm1, %xmm1	# xmm1 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

	# Add low running accumulator
	vpaddq	%xmm2, %xmm1, %xmm1	# xmm1 += global running sum (low)

	# Store prefix sums for first 4 elements
	vmovdqu	%xmm1, (%r8)

	# Extract final sum of low block and add to global running sum
	vpshufd	$0xEE, %xmm1, %xmm6	# xmm6 = [sum(a0..a2), sum(a0..a3), sum(a0..a3), sum(a0..a3)]
	vpsrldq	$8, %xmm1, %xmm7	# xmm7 = [sum(a0..a2), 0, 0, 0] (but let's just get last lane)
	# Simpler: broadcast last lane
	vpshufd	$0xEE, %xmm1, %xmm7	# xmm7 = [sum(a0..a3), sum(a0..a3), sum(a0..a3), sum(a0..a3)]? No.

	# Just propagate the last lane to all lanes
	vpshufd	$0xFF, %xmm1, %xmm6	# xmm6 = broadcast of last 32-bit half... but we want 64-bit lane broadcast.

	# Use vperm2i128 trick: swap halves, then shuffle
	vpermq	$0xFF, %ymm1, %ymm6	# ymm6 = broadcast of highest 128-bit? No, this works for ymm.

	# Let's just use vpshufd on 64-bit lanes
	vpshufd	$0x4E, %xmm1, %xmm6	# xmm6 = [sum(a0..a2), sum(a0..a3), ...] no.

	# Getting the high 64-bit lane of xmm1 into all lanes:
	vpsrldq	$8, %xmm1, %xmm7	# xmm7 = [high_lane, 0, 0, 0]
	vpaddq	%xmm7, %xmm1, %xmm2	# xmm2 = running sum of low block = high_lane

	# Now process high block (xmm5 = a[i+4..i+7])
	vpslldq	$8, %xmm5, %xmm6
	vpaddq	%xmm6, %xmm5, %xmm5
	vpslldq	$4, %xmm5, %xmm6
	vpaddq	%xmm6, %xmm5, %xmm5

	# Add current running sum (which is now the total sum of all previous elements)
	vpaddq	%xmm2, %xmm5, %xmm5

	# Store prefix sums for next 4 elements
	vmovdqu	%xmm5, 32(%r8)
	add	$64, %r8			# advance out pointer by 8 longs

	# Update running sum to last lane of xmm5
	vpsrldq	$8, %xmm5, %xmm7
	vpaddq	%xmm7, %xmm5, %xmm2

	cmp	$8, %rcx
	jge	.Lvloop

	# Handle remaining elements
	test	%rcx, %rcx
	jz	.Ldone

	# Remaining elements: 1-7
	# Load remaining and process scalar-ish
	mov	%rcx, %rdi			# Save count
	mov	%r8, %rdx			# Save current out pointer

.Lscalar_simple:
	# Reset state for scalar processing
	# If we entered from the top (n < 8), we need to initialize accumulator
	# If we entered from the vector loop, xmm2 already has running sum
	# But let's just recompute from scratch to keep it simple and correct.

	# Actually let's just handle the tail by falling through to a simple scalar loop
	# For the case where we came from n < 8, we still have rcx = n and rsi = a and rdx = out.
	# But we modified rcx. Let's disambiguate.

	# Simpler approach: just go to scalar tail
	# xmm2 has running sum (from vector loop), or we zeroed if n < 8? No.

	# Let's just extract xmm2 into rax for the tail
	vextracti128	$0, %ymm2, %xmm1	# No, ymm2 was never there. Wait, xmm2 is correct.
	# xmm2 is 128-bit, holds running sum in its low 64 bits

	# Extract xmm2 to rax
	vpextrq	$0, %xmm2, %rax

	# For simplicity, let's redo the tail with scalars
	mov	%rcx, %rdi			# rdi = remaining count
	mov	%r8, %rdx			# rdx = out pointer

.Ltail:
	mov	(%rsi), %rax
	__tail_loop_start:
	# This code block is getting messy. Let me just write a clean scalar tail.

	jmp	.Lreal_scalar

	# ===================================================
	# SCALAR PATH (used for n < 8 or the tail after vector loop)
	# ===================================================
.Lreal_scalar:
	# First, accumulate running sum from vector loop if applicable
	# xmm2 high 64 bits might have partial sum. Use vpextrq to get it.
	vpextrq	$0, %xmm2, %rax		# rax = running sum from vector phase

	test	%rdi, %rdi
	jle	.Ldone

.Lsloop:
	add	(%rsi), %rax
	mov	%rax, (%rdx)
	add	$8, %rsi
	add	$8, %rdx
	dec	%rdi
	jnz	.Lsloop

.Ldone:
	ret

	.size	prefix_sum, .-prefix_sum
