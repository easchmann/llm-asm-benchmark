	.text
	.globl scal
	.type scal, @function

scal:
	pushq	%rbp
	movq	%rsp, %rbp

	# Save callee-saved registers that we will use
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Arguments in System V:
	# %rdi = n
	# %xmm0 = a (double)
	# %rsi = x (pointer)

	# Save a in xmm register (it's already in xmm0 per calling convention)
	# We'll keep it in xmm0 throughout

	movq	%rdi, %r12	# r12 = n
	movq	%rsi, %r13	# r13 = x pointer

	# Load the scalar a into xmm0 (already there from calling convention)
	# But let's make sure: the first double arg is in xmm0

	# We need to multiply each element: x[i] = a * x[i]
	# Loop: iterate over x[0..n-1]

	# We can unroll for performance, but let's keep it simple with a loop
	# using SSE2 to process 2 doubles at a time (xmm register holds 2 doubles)

	# Since n is runtime, we'll handle the remainder

	movq	%r12, %r14	# r14 = remaining elements
	movq	%r13, %r15	# r15 = current pointer to x

	# We'll process in chunks. Let's do a simple loop.
	# For each iteration, we can load 2 doubles, multiply, store back.

	# But since the size is runtime and n >= 1, let's just do a straightforward loop
	# processing one element at a time first, or we can vectorize.

	# Let's do a vectorized approach: process pairs of doubles using xmm
	# The scalar a is in xmm0. We need to broadcast it or use mulps/mulpd.

	# Actually, xmm0 contains 'a'. For each pair of elements:
	#   load two doubles from x (xmm1)
	#   multiply xmm1 by a (but a is in xmm0, we need a in all lanes)
	#   We can use mulpd which multiplies lane-by-lane, so if xmm0 has a in both lanes, that works.
	#   But xmm0 only has 'a' in the low 64 bits. We need it in both lanes.

	# So we need to broadcast a to both lanes. We can do:
	#   movddup %xmm0, %xmm0  # now both lanes have 'a'

	# Let's save a broadcast version

	# Actually, let's restructure: save a to a memory location or use a different approach.

	# Let me use a different strategy:
	# Keep a in xmm0 (low 64 bits only initially)
	# For the multiply, we can use:
	#   movddup %xmm0, %xmm1  # xmm1 has a in both lanes
	#   load two doubles into xmm0
	#   mulpd %xmm1, %xmm0
	#   store back

	# But that clobbers xmm0. Let's use other xmm registers.

	# Plan:
	# xmm0: keep 'a' (but we need it broadcast)
	# Let's create a broadcast copy once

	# Save a to a local stack variable, or just use movddup each time (cheap)

	# Let's do:
	#   r14 = remaining count
	#   r15 = pointer
	#   Loop while r14 > 0:
	#     if r14 >= 2:
	#       load two doubles from [r15] into xmm0
	#       movddup from the loaded value? No, we need to multiply by a.
	#       Actually:
	#       movsd [r15], %xmm1    # load first double
	#       movsd 8(%r15), %xmm2  # load second double
	#       ... this is getting messy.

	# Simpler: just do one element at a time with scalar multiply.

	# Let's just do a simple loop:
	#   while n > 0:
	#     load x[i] as double
	#     multiply by a
	#     store back
	#     i++

	movapd	%xmm0, %xmm1	# xmm1 = a (copy, low 64 bits)
	movddup	%xmm1, %xmm1	# xmm1 now has a in both lanes (64-bit lanes)

.Loop:
	cmpq	$0, %r14
	jle	.Ldone

	# Load first element
	movsd	(%r15), %xmm2
	mulpd	%xmm1, %xmm2	# multiply by a (both lanes, but we only care about low)
	movsd	%xmm2, (%r15)

	# Load second element if available
	decq	%r14
	cmpq	$0, %r14
	je	.Ldone

	movsd	8(%r15), %xmm2
	mulpd	%xmm1, %xmm2
	movsd	%xmm2, 8(%r15)
	addq	$8, %r15
	decq	%r14

	jmp	.Lloop

.Ldone:
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	leave
	ret

.Lloop:
	cmpq	$0, %r14
	jle	.Ldone

	# Load first element
	movsd	(%r15), %xmm2
	mulpd	%xmm1, %xmm2
	movsd	%xmm2, (%r15)

	# Check if we can load second element
	decq	%r14
	cmpq	$0, %r14
	je	.Ldone

	movsd	8(%r15), %xmm2
	mulpd	%xmm1, %xmm2
	movsd	%xmm2, 8(%r15)
	addq	$8, %r15
	decq	%r14

	jmp	.Lloop

	.size scal, .-scal
