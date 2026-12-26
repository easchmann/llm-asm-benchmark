	.text
	.globl	sort8
	.type	sort8, @function

# void sort8(long n, long *a)
#   rdi = n   (1st argument; used once to compute group count n/8)
#   rsi = a   (2nd argument; cursor, advanced by 64 bytes per group)
#
# Sorts each consecutive block of 8 longs ascending, in place, using the
# optimal 8-input / 19-comparator sorting network, branchlessly
# (cmp + two cmovg per comparator), one 64-byte group per loop iteration.
#
# Register map: e0=r8 e1=r9 e2=r10 e3=r11 e4=r12 e5=r13 e6=r14 e7=r15
#               rax = comparator scratch, rcx = group counter.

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

	movq	%rdi, %rcx		# n (1st argument is in rdi)
	shrq	$3, %rcx		# rcx = n / 8 (n positive multiple of 8)
	jz	.Ldone			# defensive: nothing to do if count is 0

	.p2align	4
.Lloop:
	# Load group: e_k <- [rsi + 8*k], k = 0..7
	movq	0(%rsi), %r8
	movq	8(%rsi), %r9
	movq	16(%rsi), %r10
	movq	24(%rsi), %r11
	movq	32(%rsi), %r12
	movq	40(%rsi), %r13
	movq	48(%rsi), %r14
	movq	56(%rsi), %r15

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

	# Store sorted group back to the same addresses
	movq	%r8,  0(%rsi)
	movq	%r9,  8(%rsi)
	movq	%r10, 16(%rsi)
	movq	%r11, 24(%rsi)
	movq	%r12, 32(%rsi)
	movq	%r13, 40(%rsi)
	movq	%r14, 48(%rsi)
	movq	%r15, 56(%rsi)

	addq	$64, %rsi		# next group (8 longs = 64 bytes)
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
