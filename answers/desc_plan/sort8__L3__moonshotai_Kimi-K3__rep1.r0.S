	.text
	.globl	sort8
	.type	sort8, @function

# CE(X, Y): signed compare-exchange so that X = min(X, Y), Y = max(X, Y).
# %rbx must hold a scratch copy of X; branchless (cmp + 2 cmovg).
	.macro	CE x, y
	movq	\x, %rbx
	cmpq	\y, \x			# flags from X - Y (signed)
	cmovg	\y, \x			# if X > Y: X <- Y
	cmovg	%rbx, \y		# if X > Y: Y <- old X
	.endm

# void sort8(long n /* %rdi */, long *a /* %rsi */)
# Registers inside the loop:
#   %rsi = cursor p, %r12 = end (a + n)
#   v0..v7 = %rax %rcx %rdx %r8 %r9 %r10 %r11 %rdi, %rbx = swap temp
sort8:
	pushq	%rbx
	pushq	%r12

	leaq	(%rsi,%rdi,8), %r12	# end = a + n (n is now dead, %rdi reused)
	cmpq	%rsi, %r12
	jbe	.Ldone			# safety no-op if n == 0 (outside contract)

.Lloop:
	movq	0(%rsi), %rax
	movq	8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %r8
	movq	32(%rsi), %r9
	movq	40(%rsi), %r10
	movq	48(%rsi), %r11
	movq	56(%rsi), %rdi

	# 19-comparator optimal sorting network, depth 6
	# stage 1: (0,2) (1,3) (4,6) (5,7)
	CE	%rax, %rdx
	CE	%rcx, %r8
	CE	%r9, %r11
	CE	%r10, %rdi
	# stage 2: (0,4) (1,5) (2,6) (3,7)
	CE	%rax, %r9
	CE	%rcx, %r10
	CE	%rdx, %r11
	CE	%r8, %rdi
	# stage 3: (0,1) (2,3) (4,5) (6,7)
	CE	%rax, %rcx
	CE	%rdx, %r8
	CE	%r9, %r10
	CE	%r11, %rdi
	# stage 4: (2,4) (3,5)
	CE	%rdx, %r9
	CE	%r8, %r10
	# stage 5: (1,4) (3,6)
	CE	%rcx, %r9
	CE	%r8, %r11
	# stage 6: (1,2) (3,4) (5,6)
	CE	%rcx, %rdx
	CE	%r8, %r9
	CE	%r10, %r11

	movq	%rax, 0(%rsi)
	movq	%rcx, 8(%rsi)
	movq	%rdx, 16(%rsi)
	movq	%r8, 24(%rsi)
	movq	%r9, 32(%rsi)
	movq	%r10, 40(%rsi)
	movq	%r11, 48(%rsi)
	movq	%rdi, 56(%rsi)

	addq	$64, %rsi		# next block of 8 longs
	cmpq	%rsi, %r12
	ja	.Lloop			# repeat while cursor < end

.Ldone:
	popq	%r12
	popq	%rbx
	ret

	.size	sort8, .-sort8
	.section .note.GNU-stack,"",@progbits
