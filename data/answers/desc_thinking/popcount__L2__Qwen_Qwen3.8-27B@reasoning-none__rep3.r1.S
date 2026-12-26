	.text
	.globl popcount
	.type popcount, @function

popcount:
	# void popcount(long n, const unsigned long *a, long *counts)
	# System V calling convention:
	#   %rdi = n
	#   %rsi = a
	#   %rdx = counts
	# Returns void.

	# Save callee-saved registers we will use
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14

	# Load arguments into callee-saved registers
	movq	%rdi, %r12      # r12 = n
	movq	%rsi, %r13      # r13 = a
	movq	%rdx, %r14      # r14 = counts

	# Check if n <= 0 (though problem says n >= 1)
	cmpq	$0, %r12
	jle	.Ldone

	# r13 = a, r14 = counts, r12 = n
	# Use rbx as loop counter
	movq	$0, %rbx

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
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size popcount, .-popcount
