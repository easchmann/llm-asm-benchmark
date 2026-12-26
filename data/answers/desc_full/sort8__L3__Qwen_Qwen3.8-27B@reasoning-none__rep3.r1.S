	.text
	.globl sort8
	.type sort8, @function
sort8:
	# args: n in %rdi, a in %rsi
	# n is a positive multiple of 8
	# Sort each group of 8 consecutive elements in ascending order in place.

	# Save callee-saved registers we will use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14

	# Set up: %r13 = base pointer, %r12 = number of groups
	movq %rsi, %r13
	movq %rdi, %r12
	shr $3, %r12

.Lgroup_loop:
	testq %r12, %r12
	jz .Ldone

	# Load 8 longs from %r13 into registers
	# v0=%rax, v1=%rcx, v2=%rdx, v3=%r8, v4=%r9, v5=%r10, v6=%r11, v7=%r14
	movq   0(%r13), %rax
	movq   8(%r13), %rcx
	movq  16(%r13), %rdx
	movq  24(%r13), %r8
	movq  32(%r13), %r9
	movq  40(%r13), %r10
	movq  48(%r13), %r11
	movq  56(%r13), %r14

	# Selection sort: for i=0..6, for j=i+1..7, if v[i]>v[j] swap
	# using %rbx as temp register.

	# i=0, j=1: compare %rax (v0) and %rcx (v1)
	cmpq  %rcx, %rax
	movq  %rax, %rbx
	cmovgq %rcx, %rax
	cmovgq %rbx, %rcx

	# i=0, j=2: compare %rax (v0) and %rdx (v2)
	cmpq  %rdx, %rax
	movq  %rax, %rbx
	cmovgq %rdx, %rax
	cmovgq %rbx, %rdx

	# i=0, j=3: compare %rax (v0) and %r8 (v3)
	cmpq  %r8, %rax
	movq  %rax, %rbx
	cmovgq %r8, %rax
	cmovgq %rbx, %r8

	# i=0, j=4: compare %rax (v0) and %r9 (v4)
	cmpq  %r9, %rax
	movq  %rax, %rbx
	cmovgq %r9, %rax
	cmovgq %rbx, %r9

	# i=0, j=5: compare %rax (v0) and %r10 (v5)
	cmpq  %r10, %rax
	movq  %rax, %rbx
	cmovgq %r10, %rax
	cmovgq %rbx, %r10

	# i=0, j=6: compare %rax (v0) and %r11 (v6)
	cmpq  %r11, %rax
	movq  %rax, %rbx
	cmovgq %r11, %rax
	cmovgq %rbx, %r11

	# i=0, j=7: compare %rax (v0) and %r14 (v7)
	cmpq  %r14, %rax
	movq  %rax, %rbx
	cmovgq %r14, %rax
	cmovgq %rbx, %r14

	# i=1, j=2: compare %rcx (v1) and %rdx (v2)
	cmpq  %rdx, %rcx
	movq  %rcx, %rbx
	cmovgq %rdx, %rcx
	cmovgq %rbx, %rdx

	# i=1, j=3: compare %rcx (v1) and %r8 (v3)
	cmpq  %r8, %rcx
	movq  %rcx, %rbx
	cmovgq %r8, %rcx
	cmovgq %rbx, %r8

	# i=1, j=4: compare %rcx (v1) and %r9 (v4)
	cmpq  %r9, %rcx
	movq  %rcx, %rbx
	cmovgq %r9, %rcx
	cmovgq %rbx, %r9

	# i=1, j=5: compare %rcx (v1) and %r10 (v5)
	cmpq  %r10, %rcx
	movq  %rcx, %rbx
	cmovgq %r10, %rcx
	cmovgq %rbx, %r10

	# i=1, j=6: compare %rcx (v1) and %r11 (v6)
	cmpq  %r11, %rcx
	movq  %rcx, %rbx
	cmovgq %r11, %rcx
	cmovgq %rbx, %r11

	# i=1, j=7: compare %rcx (v1) and %r14 (v7)
	cmpq  %r14, %rcx
	movq  %rcx, %rbx
	cmovgq %r14, %rcx
	cmovgq %rbx, %r14

	# i=2, j=3: compare %rdx (v2) and %r8 (v3)
	cmpq  %r8, %rdx
	movq  %rdx, %rbx
	cmovgq %r8, %rdx
	cmovgq %rbx, %r8

	# i=2, j=4: compare %rdx (v2) and %r9 (v4)
	cmpq  %r9, %rdx
	movq  %rdx, %rbx
	cmovgq %r9, %rdx
	cmovgq %rbx, %r9

	# i=2, j=5: compare %rdx (v2) and %r10 (v5)
	cmpq  %r10, %rdx
	movq  %rdx, %rbx
	cmovgq %r10, %rdx
	cmovgq %rbx, %r10

	# i=2, j=6: compare %rdx (v2) and %r11 (v6)
	cmpq  %r11, %rdx
	movq  %rdx, %rbx
	cmovgq %r11, %rdx
	cmovgq %rbx, %r11

	# i=2, j=7: compare %rdx (v2) and %r14 (v7)
	cmpq  %r14, %rdx
	movq  %rdx, %rbx
	cmovgq %r14, %rdx
	cmovgq %rbx, %r14

	# i=3, j=4: compare %r8 (v3) and %r9 (v4)
	cmpq  %r9, %r8
	movq  %r8, %rbx
	cmovgq %r9, %r8
	cmovgq %rbx, %r9

	# i=3, j=5: compare %r8 (v3) and %r10 (v5)
	cmpq  %r10, %r8
	movq  %r8, %rbx
	cmovgq %r10, %r8
	cmovgq %rbx, %r10

	# i=3, j=6: compare %r8 (v3) and %r11 (v6)
	cmpq  %r11, %r8
	movq  %r8, %rbx
	cmovgq %r11, %r8
	cmovgq %rbx, %r11

	# i=3, j=7: compare %r8 (v3) and %r14 (v7)
	cmpq  %r14, %r8
	movq  %r8, %rbx
	cmovgq %r14, %r8
	cmovgq %rbx, %r14

	# i=4, j=5: compare %r9 (v4) and %r10 (v5)
	cmpq  %r10, %r9
	movq  %r9, %rbx
	cmovgq %r10, %r9
	cmovgq %rbx, %r10

	# i=4, j=6: compare %r9 (v4) and %r11 (v6)
	cmpq  %r11, %r9
	movq  %r9, %rbx
	cmovgq %r11, %r9
	cmovgq %rbx, %r11

	# i=4, j=7: compare %r9 (v4) and %r14 (v7)
	cmpq  %r14, %r9
	movq  %r9, %rbx
	cmovgq %r14, %r9
	cmovgq %rbx, %r14

	# i=5, j=6: compare %r10 (v5) and %r11 (v6)
	cmpq  %r11, %r10
	movq  %r10, %rbx
	cmovgq %r11, %r10
	cmovgq %rbx, %r11

	# i=5, j=7: compare %r10 (v5) and %r14 (v7)
	cmpq  %r14, %r10
	movq  %r10, %rbx
	cmovgq %r14, %r10
	cmovgq %rbx, %r14

	# i=6, j=7: compare %r11 (v6) and %r14 (v7)
	cmpq  %r14, %r11
	movq  %r11, %rbx
	cmovgq %r14, %r11
	cmovgq %rbx, %r14

	# Store back the sorted values
	movq %rax,   0(%r13)
	movq %rcx,   8(%r13)
	movq %rdx,  16(%r13)
	movq %r8,   24(%r13)
	movq %r9,   32(%r13)
	movq %r10,  40(%r13)
	movq %r11,  48(%r13)
	movq %r14,  56(%r13)

	# Advance to next group
	lea 64(%r13), %r13
	decq %r12
	jmp .Lgroup_loop

.Ldone:
	# Restore callee-saved registers
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size sort8, .-sort8
	.section .note.GNU-stack,"",@progbits
