	.text
	.globl sort8
	.type sort8, @function

sort8:
	# rdi = n
	# rsi = a
	# Save callee-saved registers we will clobber
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	pushq   %rbp

	# Compute end pointer: rax = a + n * 8
	leaq    0(%rsi, %rdi, 8), %rax

	# If end <= start, nothing to do
	cmpq    %rax, %rsi
	jge     .Lend_outer_loop

.Louter_loop:
	# Load 8 elements from [rsi]
	# v[0]..v[7] -> r8, r9, r10, r11, r12, r13, r14, r15
	movq    0(%rsi),  %r8
	movq    8(%rsi),  %r9
	movq    16(%rsi), %r10
	movq    24(%rsi), %r11
	movq    32(%rsi), %r12
	movq    40(%rsi), %r13
	movq    48(%rsi), %r14
	movq    56(%rsi), %r15

	# Bitonic sort network for 8 elements
	# Compare-swap helper macro:
	#   If first > second, swap them.
	#   Uses rbx as temporary register.
	#
	# For each step:
	#   movq %r1, %rbx        # rbx = first
	#   cmpq %r2, %r1         # compare first with second
	#   cmovgq %r2, %r1       # if first > second, first = second
	#   cmovgeq %rbx, %r2     # if first >= second, second = first

	# Step 0: (0,1) -> r8, r9
	movq    %r8, %rbx
	cmpq    %r9, %r8
	cmovgq  %r9, %r8
	cmovgeq %rbx, %r9

	# Step 1: (2,3) -> r10, r11
	movq    %r10, %rbx
	cmpq    %r11, %r10
	cmovgq  %r11, %r10
	cmovgeq %rbx, %r11

	# Step 2: (4,5) -> r12, r13
	movq    %r12, %rbx
	cmpq    %r13, %r12
	cmovgq  %r13, %r12
	cmovgeq %rbx, %r13

	# Step 3: (6,7) -> r14, r15
	movq    %r14, %rbx
	cmpq    %r15, %r14
	cmovgq  %r15, %r14
	cmovgeq %rbx, %r15

	# Step 4: (0,2) -> r8, r10
	movq    %r8, %rbx
	cmpq    %r10, %r8
	cmovgq  %r10, %r8
	cmovgeq %rbx, %r10

	# Step 5: (1,3) -> r9, r11
	movq    %r9, %rbx
	cmpq    %r11, %r9
	cmovgq  %r11, %r9
	cmovgeq %rbx, %r11

	# Step 6: (4,6) -> r12, r14
	movq    %r12, %rbx
	cmpq    %r14, %r12
	cmovgq  %r14, %r12
	cmovgeq %rbx, %r14

	# Step 7: (5,7) -> r13, r15
	movq    %r13, %rbx
	cmpq    %r15, %r13
	cmovgq  %r15, %r13
	cmovgeq %rbx, %r15

	# Step 8: (1,2) -> r9, r10
	movq    %r9, %rbx
	cmpq    %r10, %r9
	cmovgq  %r10, %r9
	cmovgeq %rbx, %r10

	# Step 9: (5,6) -> r13, r14
	movq    %r13, %rbx
	cmpq    %r14, %r13
	cmovgq  %r14, %r13
	cmovgeq %rbx, %r14

	# Step 10: (0,4) -> r8, r12
	movq    %r8, %rbx
	cmpq    %r12, %r8
	cmovgq  %r12, %r8
	cmovgeq %rbx, %r12

	# Step 11: (3,7) -> r11, r15
	movq    %r11, %rbx
	cmpq    %r15, %r11
	cmovgq  %r15, %r11
	cmovgeq %rbx, %r15

	# Step 12: (1,5) -> r9, r13
	movq    %r9, %rbx
	cmpq    %r13, %r9
	cmovgq  %r13, %r9
	cmovgeq %rbx, %r13

	# Step 13: (2,6) -> r10, r14
	movq    %r10, %rbx
	cmpq    %r14, %r10
	cmovgq  %r14, %r10
	cmovgeq %rbx, %r14

	# Step 14: (1,4) -> r9, r12
	movq    %r9, %rbx
	cmpq    %r12, %r9
	cmovgq  %r12, %r9
	cmovgeq %rbx, %r12

	# Step 15: (3,6) -> r11, r14
	movq    %r11, %rbx
	cmpq    %r14, %r11
	cmovgq  %r14, %r11
	cmovgeq %rbx, %r14

	# Step 16: (2,4) -> r10, r12
	movq    %r10, %rbx
	cmpq    %r12, %r10
	cmovgq  %r12, %r10
	cmovgeq %rbx, %r12

	# Step 17: (3,5) -> r11, r13
	movq    %r11, %rbx
	cmpq    %r13, %r11
	cmovgq  %r13, %r11
	cmovgeq %rbx, %r13

	# Step 18: (3,4) -> r11, r12
	movq    %r11, %rbx
	cmpq    %r12, %r11
	cmovgq  %r12, %r11
	cmovgeq %rbx, %r12

	# Store back to [rsi]
	movq    %r8,  0(%rsi)
	movq    %r9,  8(%rsi)
	movq    %r10, 16(%rsi)
	movq    %r11, 24(%rsi)
	movq    %r12, 32(%rsi)
	movq    %r13, 40(%rsi)
	movq    %r14, 48(%rsi)
	movq    %r15, 56(%rsi)

	# Advance to next block
	addq    $64, %rsi
	cmpq    %rax, %rsi
	jb      .Louter_loop

.Lend_outer_loop:
	# Restore callee-saved registers
	popq    %rbp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	ret

	.size sort8, .-sort8
