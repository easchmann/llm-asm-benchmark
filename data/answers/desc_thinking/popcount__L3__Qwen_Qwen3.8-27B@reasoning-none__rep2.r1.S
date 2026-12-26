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
	# Each ymm register holds 4 x 64-bit values
	# We can use vpmovmskb to get the most significant bits of each byte
	# But we need per-64-bit-element popcount, so let's use a different approach.
	# 
	# Actually, for x86-64 Linux, we can just use popcnt instruction on each 64-bit value.
	# Let's do a simple loop with popcnt for correctness.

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
