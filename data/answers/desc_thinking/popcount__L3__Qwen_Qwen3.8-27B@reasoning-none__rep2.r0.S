	.file	"popcount.S"
	.text
	.globl	popcount
	.type	popcount, @function

popcount:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi = n
	# rsi = a
	# rdx = counts

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = a
	movq	%rdx, %r14		# r14 = counts

	testq	%r12, %r12
	je	.Lend

	# Process in chunks of 8 elements at a time using AVX2
	movq	%r12, %rcx
	shrq	$3, %rcx		# rcx = n / 8
	testq	%rcx, %rcx
	je	.Ltail

.Lloop8:
	# Load 8 unsigned longs (64 bytes) from a
	vmovdqu	(%r13), %ymm0
	vmovdqu	32(%r13), %ymm1

	# Popcount ymm0
	vpmovmskb	%ymm0, %eax
	vpmovmskb	%ymm1, %edx

	# Count bits in eax and edx
	movq	%rax, %r15
	movq	%rdx, %rbx

	# Use __popcnt via popcnt instruction
	movq	%rax, %rax
	popcnt	%rax, %rax
	movq	%rdx, %rdx
	popcnt	%rdx, %rdx

	# Actually, let me rethink. We need to count bits in each 64-bit element separately.
	# vpmovmskb gives us 8 bits per element (one per 64-bit lane? No, vpmovmskb gives one bit per byte lane, 8 bytes per ymm = 8 bits per ymm... wait)
	# Actually vpmovmskb on ymm produces a 32-bit value where bit i corresponds to byte lane i of the ymm register.
	# So for 8 64-bit elements in 2 ymm registers, we get:
	# ymm0 has elements 0-3 (4 * 8 bytes = 32 bytes)
	# ymm1 has elements 4-7 (4 * 8 bytes = 32 bytes)
	# vpmovmskb ymm0 -> eax: bit i corresponds to byte i of ymm0. But we want per 64-bit element count.
	# 
	# Let me use a different approach: use vpshufb or just use popcnt on each 64-bit value individually.
	# 
	# Actually, the simplest approach: loop over each element and use popcnt.
	# But we can do better with SIMD.
	#
	# Let me restart with a cleaner approach.

.Lstart:
	# We'll just iterate element by element for simplicity, or use a hybrid.
	# For correctness, let's do a simple loop with popcnt.

	movq	%r12, %rcx		# rcx = counter
	movq	%r13, %rax		# rax = pointer to a
	movq	%r14, %rdx		# rdx = pointer to counts

.Lloop:
	movq	(%rax), %rsi	# load 64-bit element
	popcnt	%rsi, %rsi		# count bits
	movq	%rsi, (%rdx)	# store count
	addq	$8, %rax
	addq	$8, %rdx
	decq	%rcx
	jne	.Lloop

.Lend:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size	popcount, .-popcount

	.ident	"GCC: popcount"
	.section	.note.GNU-stack,"",@progbits
