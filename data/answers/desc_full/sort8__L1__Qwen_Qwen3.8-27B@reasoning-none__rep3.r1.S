	.text
	.globl sort8
	.type sort8, @function

sort8:
	# %rdi = n (positive multiple of 8)
	# %rsi = a (pointer to array)
	movq	%rsi, %rdx
	movq	%rdi, %rcx
	shrq	$3, %rcx

.Lskip:
	testq	%rcx, %rcx
	je	.Ldone

.Lloop:
	# Load 8 elements
	movq	0(%rdx), %rax
	movq	8(%rdx), %rbx
	movq	16(%rdx), %rcx
	movq	24(%rdx), %rdx
	movq	32(%rdx), %r8
	movq	40(%rdx), %r9
	movq	48(%rdx), %r10
	movq	56(%rdx), %r11

	# Sorting network for 8 elements using compare-swap
	# Round 1: (0,1),(2,3),(4,5),(6,7)
	cmpq	%rax, %rbx
	movq	%rax, %r14
	cmovgq	%rbx, %rax
	cmovgeq	%r14, %rbx

	cmpq	%rcx, %rdx
	movq	%rcx, %r14
	cmovgq	%rdx, %rcx
	cmovgeq	%r14, %rdx

	cmpq	%r8, %r9
	movq	%r8, %r14
	cmovgq	%r9, %r8
	cmovgeq	%r14, %r9

	cmpq	%r10, %r11
	movq	%r10, %r14
	cmovgq	%r11, %r10
	cmovgeq	%r14, %r11

	# Round 2: (0,2),(1,3),(4,6),(5,7)
	cmpq	%rax, %rcx
	movq	%rax, %r14
	cmovgq	%rcx, %rax
	cmovgeq	%r14, %rcx

	cmpq	%rbx, %rdx
	movq	%rbx, %r14
	cmovgq	%rdx, %rbx
	cmovgeq	%r14, %rdx

	cmpq	%r8, %r10
	movq	%r8, %r14
	cmovgq	%r10, %r8
	cmovgeq	%r14, %r10

	cmpq	%r9, %r11
	movq	%r9, %r14
	cmovgq	%r11, %r9
	cmovgeq	%r14, %r11

	# Round 3: (0,4),(1,5),(2,6),(3,7)
	cmpq	%rax, %r8
	movq	%rax, %r14
	cmovgq	%r8, %rax
	cmovgeq	%r14, %r8

	cmpq	%rbx, %r9
	movq	%rbx, %r14
	cmovgq	%r9, %rbx
	cmovgeq	%r14, %r9

	cmpq	%rcx, %r10
	movq	%rcx, %r14
	cmovgq	%r10, %rcx
	cmovgeq	%r14, %r10

	cmpq	%rdx, %r11
	movq	%rdx, %r14
	cmovgq	%r11, %rdx
	cmovgeq	%r14, %r11

	# Round 4: (1,2),(5,6)
	cmpq	%rbx, %rcx
	movq	%rbx, %r14
	cmovgq	%rcx, %rbx
	cmovgeq	%r14, %rcx

	cmpq	%r9, %r10
	movq	%r9, %r14
	cmovgq	%r10, %r9
	cmovgeq	%r14, %r10

	# Round 5: (0,1),(2,3),(4,5),(6,7)
	cmpq	%rax, %rbx
	movq	%rax, %r14
	cmovgq	%rbx, %rax
	cmovgeq	%r14, %rbx

	cmpq	%rcx, %rdx
	movq	%rcx, %r14
	cmovgq	%rdx, %rcx
	cmovgeq	%r14, %rdx

	cmpq	%r8, %r9
	movq	%r8, %r14
	cmovgq	%r9, %r8
	cmovgeq	%r14, %r9

	cmpq	%r10, %r11
	movq	%r10, %r14
	cmovgq	%r11, %r10
	cmovgeq	%r14, %r11

	# Round 6: (1,4),(3,6)
	cmpq	%rbx, %r8
	movq	%rbx, %r14
	cmovgq	%r8, %rbx
	cmovgeq	%r14, %r8

	cmpq	%rdx, %r10
	movq	%rdx, %r14
	cmovgq	%r10, %rdx
	cmovgeq	%r14, %r10

	# Store back
	movq	%rax, 0(%rsi)
	movq	%rbx, 8(%rsi)
	movq	%rcx, 16(%rsi)
	movq	%rdx, 24(%rsi)
	movq	%r8, 32(%rsi)
	movq	%r9, 40(%rsi)
	movq	%r10, 48(%rsi)
	movq	%r11, 56(%rsi)

	# Advance to next group
	addq	$64, %rsi
	decq	%rdi
	cmpq	$0, %rdi
	jne	.Lloop

.Ldone:
	ret

	.size sort8, .-sort8
