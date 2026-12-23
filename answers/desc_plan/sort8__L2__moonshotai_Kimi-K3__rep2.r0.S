	.text
	.globl	sort8
	.type	sort8, @function

# void sort8(long n, long *a)
#   rdi = a   (cursor, advanced by 64 per group)
#   rsi = n   (used once to compute group count)
# Sorts each consecutive block of 8 longs ascending, in place.
# Network: optimal 8-input, 19-comparator sorting network, branchless
# (cmp + two cmovg per comparator), one 64-byte group per loop iteration.

# CSWAP ra, rb: if *ra > *rb (signed), swap them.  Uses rax as scratch.
	.macro	CSWAP ra, rb
	movq	\ra, %rax
	cmpq	\rb, \ra
	cmovgq	\rb, \ra
	cmovgq	%rax, \rb
	.endm

sort8:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %rcx
	shrq	$3, %rcx		# rcx = n / 8 (n positive, multiple of 8)
	jz	.Ldone			# defensive: nothing to do if count is 0

	.p2align	4
.Lloop:
	# Load group: e0..e7 -> r8, r9, r10, r11, r12, r13, r14, r15
	movq	0(%rdi), %r8
	movq	8(%rdi), %r9
	movq	16(%rdi), %r10
	movq	24(%rdi), %r11
	movq	32(%rdi), %r12
	movq	40(%rdi), %r13
	movq	48(%rdi), %r14
	movq	56(%rdi), %r15

	# Stage A
	CSWAP	%r8,  %r10		# (0,2)
	CSWAP	%r9,  %r11		# (1,3)
	CSWAP	%r12, %r14		# (4,6)
	CSWAP	%r13, %r15		# (5,7)
	# Stage B
	CSWAP	%r8,  %r12		# (0,4)
	CSWAP	%r9,  %r13		# (1,5)
	CSWAP	%r10, %r14		# (2,6)
	CSWAP	%r11, %r15		# (3,7)
	# Stage C
	CSWAP	%r8,  %r9		# (0,1)
	CSWAP	%r10, %r11		# (2,3)
	CSWAP	%r12, %r13		# (4,5)
	CSWAP	%r14, %r15		# (6,7)
	# Stage D
	CSWAP	%r10, %r12		# (2,4)
	CSWAP	%r11, %r13		# (3,5)
	# Stage E
	CSWAP	%r9,  %r12		# (1,4)
	CSWAP	%r11, %r14		# (3,6)
	# Stage F
	CSWAP	%r9,  %r10		# (1,2)
	CSWAP	%r11, %r12		# (3,4)
	CSWAP	%r13, %r14		# (5,6)

	# Store sorted group back
	movq	%r8,  0(%rdi)
	movq	%r9,  8(%rdi)
	movq	%r10, 16(%rdi)
	movq	%r11, 24(%rdi)
	movq	%r12, 32(%rdi)
	movq	%r13, 40(%rdi)
	movq	%r14, 48(%rdi)
	movq	%r15, 56(%rdi)

	addq	$64, %rdi		# next group (8 longs = 64 bytes)
	decq	%rcx
	jnz	.Lloop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size	sort8, .-sort8
	.section	.note.GNU-stack,"",@progbits
