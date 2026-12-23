	.text
	.globl sort8
	.type sort8, @function

# void sort8(long n, long *a)
# System V AMD64: rdi = n, rsi = a
# n is a positive multiple of 8.
# For each group of 8 consecutive elements, sort them in place.

sort8:
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# rdi = n, rsi = a
	# Number of groups = n / 8
	movq %rdi, %r12
	shr $3, %r12              # r12 = n / 8

	movq $0, %r13             # r13 = group index (0-based)

	jmp .loop_check

.loop_body:
	# Compute base address: a + 8 * r13
	# r14 = a + 64 * r13
	movq %r13, %r14
	shlq $6, %r14
	addq %rsi, %r14           # r14 = base pointer for this group

	# Load 8 values
	movq 0(%r14), %rax        # v0
	movq 8(%r14), %rcx        # v1
	movq 16(%r14), %rdx       # v2
	movq 24(%r14), %r8        # v3
	movq 32(%r14), %r9        # v4
	movq 40(%r14), %r10       # v5
	movq 48(%r14), %r11       # v6
	movq 56(%r14), %r15       # v7

	# Sorting network for 8 elements: 19 comparators
	# Comparator (i,j) ensures v_i <= v_j

	# Phase 1: (0,4), (1,5), (2,6), (3,7)
	cmpq %r9, %rax            # (0,4): rax vs r9
	cmovg %rax, %r9
	cmovl %r9, %rax
	cmpq %r10, %rcx           # (1,5): rcx vs r10
	cmovg %rcx, %r10
	cmovl %r10, %rcx
	cmpq %r11, %rdx           # (2,6): rdx vs r11
	cmovg %rdx, %r11
	cmovl %r11, %rdx
	cmpq %r15, %r8            # (3,7): r8 vs r15
	cmovg %r8, %r15
	cmovl %r15, %r8

	# Phase 2: (0,2), (1,3), (4,6), (5,7)
	cmpq %rdx, %rax           # (0,2): rax vs rdx
	cmovg %rax, %rdx
	cmovl %rdx, %rax
	cmpq %r8, %rcx            # (1,3): rcx vs r8
	cmovg %rcx, %r8
	cmovl %r8, %rcx
	cmpq %r11, %r9            # (4,6): r9 vs r11
	cmovg %r9, %r11
	cmovl %r11, %r9
	cmpq %r15, %r10           # (5,7): r10 vs r15
	cmovg %r10, %r15
	cmovl %r15, %r10

	# Phase 3: (0,1), (2,3), (4,5), (6,7), (2,6), (3,7)
	cmpq %rcx, %rax           # (0,1): rax vs rcx
	cmovg %rax, %rcx
	cmovl %rcx, %rax
	cmpq %r8, %rdx            # (2,3): rdx vs r8
	cmovg %rdx, %r8
	cmovl %r8, %rdx
	cmpq %r10, %r9            # (4,5): r9 vs r10
	cmovg %r9, %r10
	cmovl %r10, %r9
	cmpq %r15, %r11           # (6,7): r11 vs r15
	cmovg %r11, %r15
	cmovl %r15, %r11
	cmpq %r11, %rdx           # (2,6): rdx vs r11
	cmovg %rdx, %r11
	cmovl %r11, %rdx
	cmpq %r15, %r8            # (3,7): r8 vs r15
	cmovg %r8, %r15
	cmovl %r15, %r8

	# Phase 4: (1,2), (3,4), (5,6), (1,6)
	cmpq %rdx, %rcx           # (1,2): rcx vs rdx
	cmovg %rcx, %rdx
	cmovl %rdx, %rcx
	cmpq %r9, %r8             # (3,4): r8 vs r9
	cmovg %r8, %r9
	cmovl %r9, %r8
	cmpq %r11, %r10           # (5,6): r10 vs r11
	cmovg %r10, %r11
	cmovl %r11, %r10
	cmpq %r11, %rcx           # (1,6): rcx vs r11
	cmovg %rcx, %r11
	cmovl %r11, %rcx

	# Phase 5: (3,5)
	cmpq %r10, %r8            # (3,5): r8 vs r10
	cmovg %r8, %r10
	cmovl %r10, %r8

	# Store sorted values back
	movq %rax,  0(%r14)
	movq %rcx,  8(%r14)
	movq %rdx,  16(%r14)
	movq %r8,   24(%r14)
	movq %r9,   32(%r14)
	movq %r10,  40(%r14)
	movq %r11,  48(%r14)
	movq %r15,  56(%r14)

	# Next group
	addq $1, %r13

.loop_check:
	cmpq %r12, %r13
	jl .loop_body

	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size sort8, .-sort8
