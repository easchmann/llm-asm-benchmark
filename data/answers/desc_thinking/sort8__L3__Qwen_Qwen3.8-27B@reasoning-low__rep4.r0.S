	.text
	.globl sort8
	.type sort8, @function
	.size sort8, .Lsort8_end - sort8

sort8:
	pushq  %r12
	pushq  %r13
	pushq  %r14
	pushq  %r15

	testq  %rdi, %rdi
	je     .Ldone

.Lloop:
	# Load 8 elements
	movq   0(%rsi),  %r8
	movq   8(%rsi),  %r9
	movq   16(%rsi), %r10
	movq   24(%rsi), %r11
	movq   32(%rsi), %r12
	movq   40(%rsi), %r13
	movq   48(%rsi), %r14
	movq   56(%rsi), %r15

	# ---- Phase 1: Sort first 4 (r8,r9,r10,r11) ascending ----
	# CE(r8, r9)
	cmpq   %r8, %r9
	movq   %r8, %rcx
	cmovle %r9, %r8
	cmovl  %rcx, %r9
	# CE(r10, r11)
	cmpq   %r10, %r11
	movq   %r10, %rcx
	cmovle %r11, %r10
	cmovl  %rcx, %r11
	# CE(r8, r10)
	cmpq   %r8, %r10
	movq   %r8, %rcx
	cmovle %r10, %r8
	cmovl  %rcx, %r10
	# CE(r9, r11)
	cmpq   %r9, %r11
	movq   %r9, %rcx
	cmovle %r11, %r9
	cmovl  %rcx, %r11
	# CE(r9, r10)
	cmpq   %r9, %r10
	movq   %r9, %rcx
	cmovle %r10, %r9
	cmovl  %rcx, %r10

	# ---- Phase 2: Sort last 4 ascending as (r15,r14,r13,r12)
	#      giving r12 >= r13 >= r14 >= r15 ----
	# CE(r15, r14)
	cmpq   %r15, %r14
	movq   %r15, %rcx
	cmovle %r14, %r15
	cmovl  %rcx, %r14
	# CE(r13, r12)
	cmpq   %r13, %r12
	movq   %r13, %rcx
	cmovle %r12, %r13
	cmovl  %rcx, %r12
	# CE(r15, r13)
	cmpq   %r15, %r13
	movq   %r15, %rcx
	cmovle %r13, %r15
	cmovl  %rcx, %r13
	# CE(r14, r12)
	cmpq   %r14, %r12
	movq   %r14, %rcx
	cmovle %r12, %r14
	cmovl  %rcx, %r12
	# CE(r14, r13)
	cmpq   %r14, %r13
	movq   %r14, %rcx
	cmovle %r13, %r14
	cmovl  %rcx, %r13

	# ---- Phase 3: Bitonic merge of 8 ----
	# 3a: stride 4
	cmpq   %r8, %r12
	movq   %r8, %rcx
	cmovle %r12, %r8
	cmovl  %rcx, %r12
	cmpq   %r9, %r13
	movq   %r9, %rcx
	cmovle %r13, %r9
	cmovl  %rcx, %r13
	cmpq   %r10, %r14
	movq   %r10, %rcx
	cmovle %r14, %r10
	cmovl  %rcx, %r14
	cmpq   %r11, %r15
	movq   %r11, %rcx
	cmovle %r15, %r11
	cmovl  %rcx, %r15

	# 3b: stride 2
	cmpq   %r8, %r10
	movq   %r8, %rcx
	cmovle %r10, %r8
	cmovl  %rcx, %r10
	cmpq   %r9, %r11
	movq   %r9, %rcx
	cmovle %r11, %r9
	cmovl  %rcx, %r11
	cmpq   %r12, %r14
	movq   %r12, %rcx
	cmovle %r14, %r12
	cmovl  %rcx, %r14
	cmpq   %r13, %r15
	movq   %r13, %rcx
	cmovle %r15, %r13
	cmovl  %rcx, %r15

	# 3c: stride 1
	cmpq   %r8, %r9
	movq   %r8, %rcx
	cmovle %r9, %r8
	cmovl  %rcx, %r9
	cmpq   %r10, %r11
	movq   %r10, %rcx
	cmovle %r11, %r10
	cmovl  %rcx, %r11
	cmpq   %r12, %r13
	movq   %r12, %rcx
	cmovle %r13, %r12
	cmovl  %rcx, %r13
	cmpq   %r14, %r15
	movq   %r14, %rcx
	cmovle %r15, %r14
	cmovl  %rcx, %r15

	# Store 8 sorted elements
	movq   %r8,  0(%rsi)
	movq   %r9,  8(%rsi)
	movq   %r10, 16(%rsi)
	movq   %r11, 24(%rsi)
	movq   %r12, 32(%rsi)
	movq   %r13, 40(%rsi)
	movq   %r14, 48(%rsi)
	movq   %r15, 56(%rsi)

	# Advance to next group
	addq   $64, %rsi
	subq   $8,  %rdi
	testq  %rdi, %rdi
	jne    .Lloop

.Ldone:
	popq   %r15
	popq   %r14
	popq   %r13
	popq   %r12
	ret

.Lsort8_end:
