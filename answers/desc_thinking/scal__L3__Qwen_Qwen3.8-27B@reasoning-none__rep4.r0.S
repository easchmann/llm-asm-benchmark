	.text
	.globl	scal
	.type	scal, @function
scal:
	# void scal(long n, double a, double *x)
	# System V ABI:
	#   %rdi = n
	#   %xmm0 = a (double)
	#   %rsi = x (pointer)
	#
	# We need to multiply each element of x by a.
	#
	# Strategy:
	# - Handle small n with scalar loop
	# - For larger n, use SIMD to process multiple elements at once
	#
	# Let's use a hybrid approach:
	#   - Use scalar for the tail (remainder after processing chunks)
	#   - Use SIMD for the bulk
	#
	# We'll process elements in groups. Let's use 256-bit (AVX2) for 4 doubles at a time,
	# or 128-bit (SSE2) for 2 doubles at a time.
	#
	# Let's go with SSE2 (128-bit) for simplicity and wide compatibility, processing 2 doubles at a time.
	# Actually, let's use AVX2 (256-bit) to process 4 doubles at a time for better throughput.
	#
	# Plan:
	#   1. Save callee-saved registers if needed (rbx, r12-r15, rbp)
	#   2. Load 'a' into a YMM register, broadcast it
	#   3. Compute number of 4-element chunks: n / 4
	#   4. Compute remainder: n % 4
	#   5. Process the remainder first (scalar), then the chunks (SIMD)
	#      OR process chunks first, then remainder
	#
	# Let's do:
	#   - remainder = n % 4
	#   - chunks = n / 4
	#   - Process chunks starting from x
	#   - Process remainder starting from x + chunks*8 (since each double is 8 bytes)
	#
	# Wait, we need to be careful with pointer arithmetic.
	#
	# Let me reconsider: 
	#   %rdi = n
	#   %xmm0 = a
	#   %rsi = x
	#
	# I'll use:
	#   %rdx for n (temp)
	#   %rcx for chunk count
	#   %r8 for remainder count
	#   %rbx for current pointer (or use %rsi and adjust)
	#
	# Actually, let me use a cleaner approach:
	#
	# Save a in a YMM register (broadcast)
	# Compute n/4 and n%4
	# Loop over chunks, doing ymm mul
	# Then handle the 0-3 remaining elements with scalar mulps... wait, these are doubles.
	# Use mulsd for remaining elements.

	# Save callee-saved registers
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	# Move arguments to registers
	movq	%rdi, %r14		# r14 = n
	movap	%xmm0, %xmm2		# xmm2 = a (we'll broadcast later)

	# Compute n / 4 and n % 4
	movq	%r14, %rcx
	andq	$3, %rcx			# rcx = n % 4
	shr	%r14, 2			# r14 = n / 4 (number of 4-element chunks)

	# Broadcast a to YMM register
	movap	%xmm2, %ymm3
	shufpd	$0, %xmm2, %xmm2	# broadcast both lanes... actually shufpd with 0 copies element 0 to both
	# Actually, let's do it properly:
	# We want ymm3 to have a in all 4 double lanes.
	# movap xmm2 from a, then:
	#   shufpd $0, xmm2, xmm2  -> puts a in both 64-bit lanes of xmm2
	#   Then vmovddup or just use vinsertf128 / vpshufd? 
	# For doubles, we can do:
	#   vmovapd xmm2, ymm3_low
	#   vinsertf128 $1, xmm2, ymm3, ymm3
	# Or simpler:
	#   vcvtsd2siq or... let me think.
	# 
	# Actually, the cleanest way with SSE2/AVX:
	#   movsd to load scalar, then use shufpd to replicate.
	# But we already have a in xmm0. Let me redo:

	# Reload a
	movapd	%xmm0, %xmm2
	
	# Broadcast a to all 4 double elements in ymm3
	# First replicate within 128-bit: shufpd with imm8=0 makes both doubles equal to a
	shufpd	$0, %xmm2, %xmm2
	# Now xmm2 has [a, a]
	# Insert into upper 128 bits of ymm3
	vmovupd	%xmm2, %ymm3
	vinsertf128	$1, %xmm2, %ymm3, %ymm3

	# If r14 == 0 (no chunks), skip the SIMD loop
	cmpq	$0, %r14
	jz	.Lskip_simd

.Lsimd_loop:
	# Process 4 doubles at a time
	# %rsi points to current position in x
	vmovupd	(%rsi), %ymm0
	vmulpd	%ymm3, %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rsi			# 4 doubles * 8 bytes = 32 bytes
	decq	%r14
	jnz	.Lsimd_loop

.Lskip_simd:
	# Now handle the remainder (rcx elements, 0-3)
	# %rsi now points to x + (n/4)*4 elements
	# We need to multiply rcx more elements

	# Handle each remaining element with scalar mulsd
	# We have rcx = number of remaining elements (0 to 3)
	testq	%rcx, %rcx
	jz	.Ldone

.Lremainder_loop:
	mulsd	%xmm2, (%rsi)		# multiply x[i] by a, store back
	addq	$8, %rsi
	decq	%rcx
	jnz	.Lremainder_loop

.Ldone:
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	scal, .-scal
