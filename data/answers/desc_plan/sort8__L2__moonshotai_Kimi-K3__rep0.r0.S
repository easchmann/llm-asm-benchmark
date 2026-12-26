	.text
	.globl	sort8
	.type	sort8, @function

	# Compare-exchange: afterwards \x <= \y (signed 64-bit).
	# cmp computes \x - \y; the two cmovg swap when \x > \y.
	.macro	CE x, y
	cmpq	\y, \x
	movq	\x, %r12
	cmovg	\y, \x
	cmovg	%r12, \y
	.endm

# void sort8(long n, long *a)
# rdi = n, rsi = a
sort8:
	pushq	%rbx
	pushq	%r12

	sarq	$3, %rdi		# k = n / 8 (number of 8-element groups)
	shlq	$6, %rdi		# total byte span = k * 64
	addq	%rsi, %rdi		# rdi = end = a + 64k
	cmpq	%rdi, %rsi
	jae	.Ldone			# k == 0: nothing to do

.Lloop:
	# load group: 0=rax 1=rcx 2=rdx 3=r8 4=r9 5=r10 6=r11 7=rbx
	movq	0(%rsi), %rax
	movq	8(%rsi), %rcx
	movq	16(%rsi), %rdx
	movq	24(%rsi), %r8
	movq	32(%rsi), %r9
	movq	40(%rsi), %r10
	movq	48(%rsi), %r11
	movq	56(%rsi), %rbx

	# Batcher odd-even mergesort network, 19 comparators
	# stage 1: (0,1) (2,3) (4,5) (6,7)
	CE	%rax, %rcx
	CE	%rdx, %r8
	CE	%r9,  %r10
	CE	%r11, %rbx
	# stage 2: (0,2) (1,3) (4,6) (5,7)
	CE	%rax, %rdx
	CE	%rcx, %r8
	CE	%r9,  %r11
	CE	%r10, %rbx
	# stage 3: (1,2) (5,6)
	CE	%rcx, %rdx
	CE	%r10, %r11
	# stage 4: (0,4) (1,5) (2,6) (3,7)
	CE	%rax, %r9
	CE	%rcx, %r10
	CE	%rdx, %r11
	CE	%r8,  %rbx
	# stage 5: (2,4) (3,5)
	CE	%rdx, %r9
	CE	%r8,  %r10
	# stage 6: (1,2) (3,4) (5,6)
	CE	%rcx, %rdx
	CE	%r8,  %r9
	CE	%r10, %r11

	# store sorted group back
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
	jb	.Lloop

.Ldone:
	popq	%r12
	popq	%rbx
	ret

	.size	sort8, .-sort8
	.section .note.GNU-stack,"",@progbits
