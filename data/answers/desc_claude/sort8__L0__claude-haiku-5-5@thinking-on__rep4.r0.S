# void sort8(long n, long *a)
# System V AMD64 ABI: rdi = n, rsi = a
# Sorts each consecutive group of 8 longs in place using a fixed
# 19-comparator sorting network (branchless, cmov-based).

	.text
	.globl	sort8
	.type	sort8, @function

# Compare-exchange: after CE x, y (x = index i < index j in NET),
# x holds min(x, y) and y holds max(x, y). Uses %rsi as scratch.
# Flags from cmp survive the cmov instructions.
	.macro CE x, y
	mov	\x, %rsi
	cmp	\y, \x			# flags = x - y (signed)
	cmovg	\y, \x			# if x > y: x = y  (min goes to x)
	cmovg	%rsi, \y		# if x > y: y = old x (max goes to y)
	.endm

sort8:
	push	%rbx
	push	%r12
	push	%r13

	test	%rdi, %rdi
	jle	2f

	mov	%rsi, %r12		# r12 = current group pointer
	lea	(%rsi,%rdi,8), %r13	# r13 = end pointer (a + n)

1:
	# Load group: v0..v7 -> rax, rbx, rcx, rdx, r8, r9, r10, r11
	mov	0(%r12),  %rax
	mov	8(%r12),  %rbx
	mov	16(%r12), %rcx
	mov	24(%r12), %rdx
	mov	32(%r12), %r8
	mov	40(%r12), %r9
	mov	48(%r12), %r10
	mov	56(%r12), %r11

	# Layer 1: (0,1) (2,3) (4,5) (6,7)
	CE	%rax, %rbx
	CE	%rcx, %rdx
	CE	%r8,  %r9
	CE	%r10, %r11

	# Layer 2: (0,2) (1,3) (4,6) (5,7)
	CE	%rax, %rcx
	CE	%rbx, %rdx
	CE	%r8,  %r10
	CE	%r9,  %r11

	# Layer 3: (1,2) (5,6)
	CE	%rbx, %rcx
	CE	%r9,  %r10

	# Layer 4: (0,4) (3,7) (1,5) (2,6)
	CE	%rax, %r8
	CE	%rdx, %r11
	CE	%rbx, %r9
	CE	%rcx, %r10

	# Layer 5: (1,4) (3,6)
	CE	%rbx, %r8
	CE	%rdx, %r10

	# Layer 6: (2,4) (3,5)
	CE	%rcx, %r8
	CE	%rdx, %r9

	# Layer 7: (3,4)
	CE	%rdx, %r8

	# Store group back
	mov	%rax, 0(%r12)
	mov	%rbx, 8(%r12)
	mov	%rcx, 16(%r12)
	mov	%rdx, 24(%r12)
	mov	%r8,  32(%r12)
	mov	%r9,  40(%r12)
	mov	%r10, 48(%r12)
	mov	%r11, 56(%r12)

	add	$64, %r12
	cmp	%r13, %r12
	jb	1b

2:
	pop	%r13
	pop	%r12
	pop	%rbx
	ret

	.size	sort8, .-sort8

	.section .note.GNU-stack,"",@progbits
