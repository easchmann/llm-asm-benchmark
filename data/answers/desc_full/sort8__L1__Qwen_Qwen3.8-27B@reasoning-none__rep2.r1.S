	.text
	.globl sort8
	.type sort8, @function

sort8:
	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# System V: %rdi = n, %rsi = a
	movq %rdi, %r14		# r14 = n
	movq %rsi, %r12		# r12 = a

	# r13 = current pointer (starts at a)
	movq %r12, %r13

	# r15 = n/8 = number of groups
	movq %r14, %r15
	shrq $3, %r15			# r15 = n/8

.Lgroup_loop:
	cmpq $0, %r15
	je .Ldone

	# Load 8 longs starting at %r13
	movq 0(%r13), %rax		# e0
	movq 8(%r13), %rcx		# e1
	movq 16(%r13), %rdx		# e2
	movq 24(%r13), %r8		# e3
	movq 32(%r13), %rbx		# e4
	movq 40(%r13), %r9		# e5
	movq 48(%r13), %r10		# e6
	movq 56(%r13), %r11		# e7

	# Sort 8 elements using a sorting network (19 comparators)
	# We'll use a standard 8-element sorting network.
	# Comparators: (i,j) means compare and swap elements i and j so that element i <= element j.

	# Stage 1: Sort pairs
	# (0,1)
	cmpq %rcx, %rax
	cmovg %rax, %rdi		# if a[0] > a[1], set temp
	cmovg %rcx, %rax
	cmovg %rdi, %rcx
	# (2,3)
	cmpq %r8, %rdx
	cmovg %rdx, %r10
	cmovg %r8, %rdx
	cmovg %r10, %r8
	# (4,5)
	cmpq %r9, %rbx
	cmovg %rbx, %r11
	cmovg %r9, %rbx
	cmovg %r11, %r9
	# (6,7)
	cmpq %r11, %r10
	cmovg %r10, %rdi
	cmovg %r11, %r10
	cmovg %rdi, %r11

	# Stage 2: Sort 4-element groups
	# (0,2)
	cmpq %rdx, %rax
	cmovg %rax, %rdi
	cmovg %rdx, %rax
	cmovg %rdi, %rdx
	# (1,3)
	cmpq %r8, %rcx
	cmovg %rcx, %rdi
	cmovg %r8, %rcx
	cmovg %rdi, %r8
	# (4,6)
	cmpq %r10, %rbx
	cmovg %rbx, %rdi
	cmovg %r10, %rbx
	cmovg %rdi, %r10
	# (5,7)
	cmpq %r11, %r9
	cmovg %r9, %rdi
	cmovg %r11, %r9
	cmovg %rdi, %r11

	# Stage 3: Merge
	# (0,4)
	cmpq %rbx, %rax
	cmovg %rax, %rdi
	cmovg %rbx, %rax
	cmovg %rdi, %rbx
	# (1,5)
	cmpq %r9, %rcx
	cmovg %rcx, %rdi
	cmovg %r9, %rcx
	cmovg %rdi, %r9
	# (2,6)
	cmpq %r10, %rdx
	cmovg %rdx, %rdi
	cmovg %r10, %rdx
	cmovg %rdi, %r10
	# (3,7)
	cmpq %r11, %r8
	cmovg %r8, %rdi
	cmovg %r11, %r8
	cmovg %rdi, %r11

	# Stage 4: Final sorts
	# (1,2)
	cmpq %rdx, %rcx
	cmovg %rcx, %rdi
	cmovg %rdx, %rcx
	cmovg %rdi, %rdx
	# (5,6)
	cmpq %r10, %r9
	cmovg %r9, %rdi
	cmovg %r10, %r9
	cmovg %rdi, %r10
	# (2,4)
	cmpq %rbx, %rdx
	cmovg %rdx, %rdi
	cmovg %rbx, %rdx
	cmovg %rdi, %rbx
	# (3,5)
	cmpq %r9, %r8
	cmovg %r8, %rdi
	cmovg %r9, %r8
	cmovg %rdi, %r9
	# (3,4)
	cmpq %rbx, %r8
	cmovg %r8, %rdi
	cmovg %rbx, %r8
	cmovg %rdi, %rbx
	# (2,4) again
	cmpq %rbx, %rdx
	cmovg %rdx, %rdi
	cmovg %rbx, %rdx
	cmovg %rdi, %rbx
	# (1,2) again
	cmpq %rdx, %rcx
	cmovg %rcx, %rdi
	cmovg %rdx, %rcx
	cmovg %rdi, %rdx

	# Store back
	movq %rax, 0(%r13)
	movq %rcx, 8(%r13)
	movq %rdx, 16(%r13)
	movq %r8, 24(%r13)
	movq %rbx, 32(%r13)
	movq %r9, 40(%r13)
	movq %r10, 48(%r13)
	movq %r11, 56(%r13)

	# Advance to next group
	addq $64, %r13
	decq %r15
	jmp .Lgroup_loop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	leave
	ret

	.size sort8, .-sort8
