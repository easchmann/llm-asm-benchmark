	.text
	.globl sort8
	.type sort8, @function
sort8:
	# rdi = n, rsi = a
	# rdi becomes number of groups = n >> 3
	shr $3, %rdi

	# Save callee-saved registers we will use: rbx, rbp
	pushq %rbx
	pushq %rbp

.Lloop:
	# Load 8 longs from rsi into rax, rcx, rdx, r8, r9, r10, r11, rbx
	movq (%rsi), %rax
	movq 8(%rsi), %rcx
	movq 16(%rsi), %rdx
	movq 24(%rsi), %r8
	movq 32(%rsi), %r9
	movq 40(%rsi), %r10
	movq 48(%rsi), %r11
	movq 56(%rsi), %rbx

	# Compare-exchange network
	# (0,1): rax, rcx
	movq %rax, %rbp
	cmpq %rcx, %rax
	cmovgq %rcx, %rax
	cmovgq %rbp, %rcx

	# (2,3): rdx, r8
	movq %rdx, %rbp
	cmpq %r8, %rdx
	cmovgq %r8, %rdx
	cmovgq %rbp, %r8

	# (4,5): r9, r10
	movq %r9, %rbp
	cmpq %r10, %r9
	cmovgq %r10, %r9
	cmovgq %rbp, %r10

	# (6,7): r11, rbx
	movq %r11, %rbp
	cmpq %rbx, %r11
	cmovgq %rbx, %r11
	cmovgq %rbp, %rbx

	# (0,2): rax, rdx
	movq %rax, %rbp
	cmpq %rdx, %rax
	cmovgq %rdx, %rax
	cmovgq %rbp, %rdx

	# (1,3): rcx, r8
	movq %rcx, %rbp
	cmpq %r8, %rcx
	cmovgq %r8, %rcx
	cmovgq %rbp, %r8

	# (4,6): r9, r11
	movq %r9, %rbp
	cmpq %r11, %r9
	cmovgq %r11, %r9
	cmovgq %rbp, %r11

	# (5,7): r10, rbx
	movq %r10, %rbp
	cmpq %rbx, %r10
	cmovgq %rbx, %r10
	cmovgq %rbp, %rbx

	# (1,2): rcx, rdx
	movq %rcx, %rbp
	cmpq %rdx, %rcx
	cmovgq %rdx, %rcx
	cmovgq %rbp, %rdx

	# (5,6): r10, r11
	movq %r10, %rbp
	cmpq %r11, %r10
	cmovgq %r11, %r10
	cmovgq %rbp, %r11

	# (0,4): rax, r9
	movq %rax, %rbp
	cmpq %r9, %rax
	cmovgq %r9, %rax
	cmovgq %rbp, %r9

	# (3,7): r8, rbx
	movq %r8, %rbp
	cmpq %rbx, %r8
	cmovgq %rbx, %r8
	cmovgq %rbp, %rbx

	# (1,5): rcx, r10
	movq %rcx, %rbp
	cmpq %r10, %rcx
	cmovgq %r10, %rcx
	cmovgq %rbp, %r10

	# (2,6): rdx, r11
	movq %rdx, %rbp
	cmpq %r11, %rdx
	cmovgq %r11, %rdx
	cmovgq %rbp, %r11

	# (1,4): rcx, r9
	movq %rcx, %rbp
	cmpq %r9, %rcx
	cmovgq %r9, %rcx
	cmovgq %rbp, %r9

	# (3,6): r8, r11
	movq %r8, %rbp
	cmpq %r11, %r8
	cmovgq %r11, %r8
	cmovgq %rbp, %r11

	# (2,4): rdx, r9
	movq %rdx, %rbp
	cmpq %r9, %rdx
	cmovgq %r9, %rdx
	cmovgq %rbp, %r9

	# (3,5): r8, r10
	movq %r8, %rbp
	cmpq %r10, %r8
	cmovgq %r10, %r8
	cmovgq %rbp, %r10

	# (3,4): r8, r9
	movq %r8, %rbp
	cmpq %r9, %r8
	cmovgq %r9, %r8
	cmovgq %rbp, %r9

	# Store back
	movq %rax, (%rsi)
	movq %rcx, 8(%rsi)
	movq %rdx, 16(%rsi)
	movq %r8, 24(%rsi)
	movq %r9, 32(%rsi)
	movq %r10, 40(%rsi)
	movq %r11, 48(%rsi)
	movq %rbx, 56(%rsi)

	# Advance to next group
	addq $64, %rsi
	decq %rdi
	jnz .Lloop

	popq %rbp
	popq %rbx
	ret
	.size sort8, .-sort8
