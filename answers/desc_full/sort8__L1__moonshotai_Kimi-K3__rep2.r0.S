# void sort8(long n, long *a)
#
# %rdi = n (positive multiple of 8)
# %rsi = a (array of n int64_t, sorted in place, 8 elements per group)
#
# Each block of 8 consecutive longs is loaded into registers and sorted
# with a branch-free 19-comparator sorting network (Batcher odd-even
# mergesort) built from cmp/cmov, then written back.

	.text
	.globl	sort8
	.type	sort8, @function

	# Compare-exchange: afterwards \x = min(\x,\y), \y = max(\x,\y).
	# Signed 64-bit comparison.  %rbp is the scratch register.
	.macro	CE x, y
	movq	\x, %rbp
	cmpq	\y, \x
	cmovg	\y, \x
	cmovg	%rbp, \y
	.endm

sort8:
	pushq	%rbx
	pushq	%rbp
	leaq	(%rsi,%rdi,8), %rdi	# %rdi = end of array

.Lblock:
	# load the 8 elements of the current group
	movq	0(%rsi),  %rax		# x0
	movq	8(%rsi),  %rcx		# x1
	movq	16(%rsi), %rdx		# x2
	movq	24(%rsi), %r8		# x3
	movq	32(%rsi), %r9		# x4
	movq	40(%rsi), %r10		# x5
	movq	48(%rsi), %r11		# x6
	movq	56(%rsi), %rbx		# x7

	# ---- sorting network for 8 inputs (19 comparators) ----
	CE	%rax, %rcx		# (0,1)
	CE	%rdx, %r8		# (2,3)
	CE	%r9,  %r10		# (4,5)
	CE	%r11, %rbx		# (6,7)

	CE	%rax, %rdx		# (0,2)
	CE	%rcx, %r8		# (1,3)
	CE	%r9,  %r11		# (4,6)
	CE	%r10, %rbx		# (5,7)

	CE	%rcx, %rdx		# (1,2)
	CE	%r10, %r11		# (5,6)

	CE	%rax, %r9		# (0,4)
	CE	%rdx, %r11		# (2,6)
	CE	%rcx, %r10		# (1,5)
	CE	%r8,  %rbx		# (3,7)

	CE	%rdx, %r9		# (2,4)
	CE	%r8,  %r10		# (3,5)

	CE	%rcx, %rdx		# (1,2)
	CE	%r8,  %r9		# (3,4)
	CE	%r10, %r11		# (5,6)

	# store the sorted group back
	movq	%rax, 0(%rsi)
	movq	%rcx, 8(%rsi)
	movq	%rdx, 16(%rsi)
	movq	%r8,  24(%rsi)
	movq	%r9,  32(%rsi)
	movq	%r10, 40(%rsi)
	movq	%r11, 48(%rsi)
	movq	%rbx, 56(%rsi)

	addq	$64, %rsi
	cmpq	%rdi, %rsi
	jb	.Lblock

	popq	%rbp
	popq	%rbx
	ret
	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
