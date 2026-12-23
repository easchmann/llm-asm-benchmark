	.text
	.globl popcount
	.type popcount, @function
popcount:
	# void popcount(long n, const unsigned long *a, long *counts)
	# rdi = n
	# rsi = a
	# rdx = counts
	# System V: rdi, rsi, rdx are first three args
	
	# We will loop over each element, count bits, store result.
	# n is in rdi
	# a is in rsi
	# counts is in rdx
	
	testq %rdi, %rdi
	jle .Ldone  # n <= 0, but problem says n >= 1, still guard
	
	# Use a simple loop
	# r8 = index (0 to n-1)
	# Load a[i], count bits, store to counts[i]
	
	movq %rsi, %r9   # r9 = pointer to a
	movq %rdx, %r10  # r10 = pointer to counts
	movq $0, %r8     # r8 = index
	
.Lloop:
	# Load a[index]
	movq (%r9,%r8,8), %rax
	
	# Count bits in rax
	# Use tzcnt/bsf loop or use popcnt if available
	# Since AVX2 is allowed, POPCNT is definitely available (AVX2 implies POPCNT)
	# Let's just use popcnt directly!
	movq %rax, %rcx
	popcntq %rcx, %rcx
	
	# Store to counts[index]
	movq %rcx, (%r10,%r8,8)
	
	# Increment index
	incq %r8
	cmpq %rdi, %r8
	jne .Lloop
	
.Ldone:
	ret
	
	.size popcount, .-popcount
