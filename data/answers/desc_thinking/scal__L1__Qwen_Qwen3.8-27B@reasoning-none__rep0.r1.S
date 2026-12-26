	.text
	.globl scal
	.type scal, @function

scal:
	# Arguments (System V ABI):
	#   %rdi = n (long)
	#   %xmm0 = a (double)
	#   %rsi = x (double*)
	#
	# We need to compute: x[i] = a * x[i] for i in 0..n-1
	#
	# Strategy:
	# - Keep the scalar a in a register (broadcast for vector ops)
	# - Process 4 doubles at a time using AVX (ymm registers) where possible
	# - Handle remainder with scalar or SSE

	# Save callee-saved registers we'll use
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Set up frame (optional but good practice)
	movq	%rsp, %rbp

	# r12 = n
	movq	%rdi, %r12
	# r13 = x pointer
	movq	%rsi, %r13

	# Save a in a register. a is in xmm0 initially.
	# We'll broadcast it for use with AVX/SSE multiplies.
	# Move a to a local stack slot or keep in a ymm register.
	# Let's keep a in ymm16 (broadcasted) for vector operations.
	# But we need to handle alignment and remainder.

	# Let's use a simpler approach: 
	# - Use AVX to process 4 doubles at a time (32 bytes)
	# - Use scalar for the remaining 0-3 doubles

	# First, broadcast 'a' to all 4 lanes of a ymm register.
	# xmm0 contains a. We can use vbroadcastsd to broadcast to ymm.
	# But vbroadcastsd broadcasts from memory or xmm.
	# Let's store a to a local variable on stack, or use a trick.

	# Actually, we can do:
	#   movq  %rsp, %r14    # r14 = stack pointer (for potential local vars)
	#   subq  $16, %rsp     # space for a double if needed
	#   movsd %xmm0, (%rsp)
	#   vbroadcastsd (%rsp), %ymm16

	# But to avoid stack allocation complexity, let's just use:
	#   Keep a in xmm0, and for each vector chunk, we can multiply using
	#   the fact that we can do scalar multiplies or use a pre-broadcasted register.

	# Simpler: use scalar loop with AVX for the main body.
	# Let's process in chunks of 4 using YMM registers.

	# We need to handle alignment. Since x is a pointer to double,
	# it should be 8-byte aligned. For 32-byte aligned loads, we might
	# need to handle unaligned case.

	# For simplicity and correctness, let's do:
	# 1. Handle up to 7 unaligned elements at the start to get 32-byte aligned
	# 2. Process 4 at a time (32 bytes)
	# 3. Handle remaining 0-3 elements

	# But n is small in many cases, so let's just do a simple scalar loop
	# with SSE for 2 at a time, or even just scalar.

	# Given the requirements and simplicity, let's do:
	# - If n >= 4, process 4 at a time using AVX (unaligned is fine)
	# - Else process one at a time

	# Actually, let's just do a simple scalar loop. It's clear and correct.
	# We can optimize later if needed.

	# Save a in a register for the loop
	# Use xmm0 for a, and we'll use xmm1 for temp

	# a is in xmm0. Let's keep it there.
	# We'll iterate r14 = 0 to n-1

	movq	$0, %r14		# r14 = i (loop counter)

	.Lloop:
	cmpq	%r12, %r14
	jge		.Ldone

	# Load x[i]
	movsd	(%r13, %r14, 8), %xmm2
	# Multiply by a (in xmm0)
	mulsd	%xmm0, %xmm2
	# Store back
	movsd	%xmm2, (%r13, %r14, 8)

	incq	%r14
	jmp		.Lloop

	.Ldone:
	# Restore callee-saved registers
	leave
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size scal, .-scal
