	.text
	.globl	sort8
	.type	sort8, @function

# Sort the two signed 64-bit registers so that lo <= hi.
# The comparison and both conditional moves use the same flags.
	.macro	SORT_PAIR lo, hi
	movq	\lo, %rbx
	cmpq	\hi, \lo
	cmovgq	\hi, \lo
	cmovgq	%rbx, \hi
	.endm

sort8:
	# rdi = n, rsi = a
	pushq	%rbx
	pushq	%r12
	pushq	%r13

	leaq	(%rsi,%rdi,8), %r13	# End address
	movq	%rsi, %r12		# Current group address

.Lgroup:
	# Load one group of eight elements.
	movq	 0(%r12), %rax
	movq	 8(%r12), %rcx
	movq	16(%r12), %rdx
	movq	24(%r12), %rdi
	movq	32(%r12), %r8
	movq	40(%r12), %r9
	movq	48(%r12), %r10
	movq	56(%r12), %r11

	# Batcher's 19-comparator sorting network for eight elements.
	SORT_PAIR %rax, %rcx		# (0,1)
	SORT_PAIR %rdx, %rdi		# (2,3)
	SORT_PAIR %r8,  %r9		# (4,5)
	SORT_PAIR %r10, %r11		# (6,7)

	SORT_PAIR %rax, %rdx		# (0,2)
	SORT_PAIR %rcx, %rdi		# (1,3)
	SORT_PAIR %r8,  %r10		# (4,6)
	SORT_PAIR %r9,  %r11		# (5,7)

	SORT_PAIR %rcx, %rdx		# (1,2)
	SORT_PAIR %r9,  %r10		# (5,6)
	SORT_PAIR %rax, %r8		# (0,4)
	SORT_PAIR %rdi, %r11		# (3,7)

	SORT_PAIR %rcx, %r9		# (1,5)
	SORT_PAIR %rdx, %r10		# (2,6)

	SORT_PAIR %rcx, %r8		# (1,4)
	SORT_PAIR %rdi, %r10		# (3,6)

	SORT_PAIR %rdx, %r8		# (2,4)
	SORT_PAIR %rdi, %r9		# (3,5)

	SORT_PAIR %rdi, %r8		# (3,4)

	# Store the sorted group.
	movq	%rax,  0(%r12)
	movq	%rcx,  8(%r12)
	movq	%rdx, 16(%r12)
	movq	%rdi, 24(%r12)
	movq	%r8,  32(%r12)
	movq	%r9,  40(%r12)
	movq	%r10, 48(%r12)
	movq	%r11, 56(%r12)

	addq	$64, %r12
	cmpq	%r13, %r12
	jne	.Lgroup

	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	sort8, .-sort8
	.section .note.GNU-stack,"",@progbits
