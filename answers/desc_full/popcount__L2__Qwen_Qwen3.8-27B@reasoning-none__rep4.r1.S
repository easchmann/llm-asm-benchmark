	.text
	.globl popcount
	.type popcount, @function

popcount:
	# System V x86-64 calling convention:
	#   rdi = n
	#   rsi = a (const unsigned long *)
	#   rdx = counts (long *)
	
	# We'll use scalar POPCNT for simplicity and correctness.
	# Save callee-saved registers we use.
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = a
	movq	%rdx, %r14		# r14 = counts
	
	# Check if n is 0 (shouldn't happen per spec, but be safe)
	cmpq	$0, %r12
	jle	.Ldone
	
	# Move n to rcx for use as loop counter
	movq	%r12, %rcx
	
	# Loop: process each element
.Lloop:
	# Load 64-bit value from a
	movq	(%r13), %rax
	
	# Count bits using POPCNT
	popcnt	%rax, %rax		# rax = popcount(rax)
	
	# Store to counts
	movq	%rax, (%r14)
	
	# Advance pointers
	leaq	8(%r13), %r13
	leaq	8(%r14), %r14
	
	# Decrement counter and loop
	decq	%rcx
	jne	.Lloop
	
.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size popcount, .-popcount
