	.text
	.globl popcount
	.type popcount, @function

popcount:
	# void popcount(long n, const unsigned long *a, long *counts)
	# System V: 
	#   %rdi = n
	#   %rsi = a
	#   %rdx = counts
	# Returns void.

	# Save callee-saved registers we will use
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r14

	# Arguments:
	# %rdi = n
	# %rsi = a
	# %rdx = counts

	movq	%rdi, %r12      # r12 = n
	movq	%rsi, %r13      # r13 = a
	movq	%rdx, %r14      # r14 = counts

	# Check if n is small enough to use scalar loop only
	# We'll use AVX2 for the main loop.
	# AVX2 with 4 64-bit elements per ymm register = 4 elements per iteration.
	# Let's process 4 elements per iteration in the main loop.
	# Actually, let's think about this more carefully.
	# 
	# For each 64-bit word a_i, we need to count the number of set bits (popcount).
	# AVX2 has VPOPCNTQ? No, that's not standard AVX2. 
	# VPOPCNTB/D/Q are not part of standard AVX2. They are in BMI1 (vpopcntq in some extensions).
	# Wait, VPOPCNTQ is not in AVX2. Let me reconsider.
	#
	# Actually, x86-64 has the POPCNT instruction for scalar 64-bit popcount.
	# For SIMD, we don't have a direct popcount in AVX2.
	#
	# One approach: use the scalar POPCNT instruction for each element.
	# But that's not using SIMD effectively.
	#
	# Alternative: We can use AVX2 to do a bit-sliced popcount algorithm.
	# This is complex. Let me think of a simpler approach.
	#
	# Actually, let's just use the scalar POPCNT instruction in a loop.
	# It's simple and correct. The requirements say we MAY use SSE2/AVX/AVX2, not must.
	#
	# Let's use a simple loop with POPCNT.

	# Check if n == 0 (though problem says n >= 1)
	cmpq	$0, %r12
	jle	.Ldone

	# r13 = a, r14 = counts, r12 = n
	# Loop counter
	movq	%r12, %r15     # r15 = i (loop counter)
	movq	$0, %rbx       # rbx = i = 0

.Lloop:
	cmpq	%r12, %rbx
	jge	.Ldone

	# Load a[rbx]
	movq	(%r13, %rbx, 8), %rax
	# Popcount
	popcntq	%rax, %rax
	# Store to counts[rbx]
	movq	%rax, (%r14, %rbx, 8)
	# Increment
	addq	$1, %rbx
	jmp	.Lloop

.Ldone:
	# Restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size popcount, .-popcount
