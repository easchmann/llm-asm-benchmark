	.text
	.globl sort8
	.type sort8, @function

# void sort8(long n, long *a)
# rdi = n, rsi = a
# n is a positive multiple of 8

sort8:
	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13

	# rbx = n / 8 = number of blocks
	movq %rdi, %rbx
	shrq $3, %rbx

.L_loop:
	# Load 8 elements:
	# rax=a[0], rcx=a[1], rdx=a[2], r8=a[3], r9=a[4], r10=a[5], r11=a[6], r12=a[7]
	movq  (%rsi),   %rax
	movq  8(%rsi),  %rcx
	movq  16(%rsi), %rdx
	movq  24(%rsi), %r8
	movq  32(%rsi), %r9
	movq  40(%rsi), %r10
	movq  48(%rsi), %r11
	movq  56(%rsi), %r12

	# Sorting network for 8 elements (19 comparisons)
	# min/max of (X, Y): X=min, Y=max
	#   mov %r13, X
	#   cmp X, Y
	#   cmovg X, Y
	#   cmovge Y, %r13

	# Stage 1: (0,1) (2,3) (4,5) (6,7)
	movq %rax, %r13
	cmpq %rax, %rcx
	cmovg %rcx, %rax
	cmovge %r13, %rcx

	movq %rdx, %r13
	cmpq %rdx, %r8
	cmovg %r8, %rdx
	cmovge %r13, %r8

	movq %r9, %r13
	cmpq %r9, %r10
	cmovg %r10, %r9
	cmovge %r13, %r10

	movq %r11, %r13
	cmpq %r11, %r12
	cmovg %r12, %r11
	cmovge %r13, %r12

	# Stage 2: (0,2) (1,3) (4,6) (5,7)
	movq %rax, %r13
	cmpq %rax, %rdx
	cmovg %rdx, %rax
	cmovge %r13, %rdx

	movq %rcx, %r13
	cmpq %rcx, %r8
	cmovg %r8, %rcx
	cmovge %r13, %r8

	movq %r9, %r13
	cmpq %r9, %r11
	cmovg %r11, %r9
	cmovge %r13, %r11

	movq %r10, %r13
	cmpq %r10, %r12
	cmovg %r12, %r10
	cmovge %r13, %r12

	# Stage 3: (0,4) (1,5) (2,6) (3,7)
	movq %rax, %r13
	cmpq %rax, %r9
	cmovg %r9, %rax
	cmovge %r13, %r9

	movq %rcx, %r13
	cmpq %rcx, %r10
	cmovg %r10, %rcx
	cmovge %r13, %r10

	movq %rdx, %r13
	cmpq %rdx, %r11
	cmovg %r11, %rdx
	cmovge %r13, %r11

	movq %r8, %r13
	cmpq %r8, %r12
	cmovg %r12, %r8
	cmovge %r13, %r12

	# Stage 4: (1,4) (2,5) (3,6)
	movq %rcx, %r13
	cmpq %rcx, %r9
	cmovg %r9, %rcx
	cmovge %r13, %r9

	movq %rdx, %r13
	cmpq %rdx, %r10
	cmovg %r10, %rdx
	cmovge %r13, %r10

	movq %r8, %r13
	cmpq %r8, %r11
	cmovg %r11, %r8
	cmovge %r13, %r11

	# Stage 5: (1,2) (5,6)
	movq %rcx, %r13
	cmpq %rcx, %rdx
	cmovg %rdx, %rcx
	cmovge %r13, %rdx

	movq %r10, %r13
	cmpq %r10, %r11
	cmovg %r11, %r10
	cmovge %r13, %r11

	# Store sorted results back
	movq %rax,  (%rsi)
	movq %rcx,  8(%rsi)
	movq %rdx,  16(%rsi)
	movq %r8,   24(%rsi)
	movq %r9,   32(%rsi)
	movq %r10,  40(%rsi)
	movq %r11,  48(%rsi)
	movq %r12,  56(%rsi)

	addq $64, %rsi
	decq %rbx
	jne .L_loop

	popq %r13
	popq %r12
	popq %rbx
	ret

	.size sort8, .-sort8
