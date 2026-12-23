	.globl sort8
	.type sort8, @function
sort8:
	pushq	%r12
	pushq	%r13
	leaq	(%rsi, %rdi, 8), %r13

.Lsort8_loop:
	movq	0(%rsi),	%rax
	movq	8(%rsi),	%rcx
	movq	16(%rsi),	%rdx
	movq	24(%rsi),	%rdi
	movq	32(%rsi),	%r8
	movq	40(%rsi),	%r9
	movq	48(%rsi),	%r10
	movq	56(%rsi),	%r11

	# --- Sort first half [rax, rcx, rdx, rdi] (5 comparators) ---
	# (0,2)
	cmpq	%rdx, %rax
	movq	%rax, %r12
	cmovg	%rdx, %rax
	cmovg	%r12, %rdx
	# (1,3)
	cmpq	%rdi, %rcx
	movq	%rcx, %r12
	cmovg	%rdi, %rcx
	cmovg	%r12, %rdi
	# (0,1)
	cmpq	%rcx, %rax
	movq	%rax, %r12
	cmovg	%rcx, %rax
	cmovg	%r12, %rcx
	# (2,3)
	cmpq	%rdi, %rdx
	movq	%rdx, %r12
	cmovg	%rdi, %rdx
	cmovg	%r12, %rdi
	# (1,2)
	cmpq	%rdx, %rcx
	movq	%rcx, %r12
	cmovg	%rdx, %rcx
	cmovg	%r12, %rdx

	# --- Sort second half [r8, r9, r10, r11] (5 comparators) ---
	# (4,6)
	cmpq	%r10, %r8
	movq	%r8, %r12
	cmovg	%r10, %r8
	cmovg	%r12, %r10
	# (5,7)
	cmpq	%r11, %r9
	movq	%r9, %r12
	cmovg	%r11, %r9
	cmovg	%r12, %r11
	# (4,5)
	cmpq	%r9, %r8
	movq	%r8, %r12
	cmovg	%r9, %r8
	cmovg	%r12, %r9
	# (6,7)
	cmpq	%r11, %r10
	movq	%r10, %r12
	cmovg	%r11, %r10
	cmovg	%r12, %r11
	# (5,6)
	cmpq	%r10, %r9
	movq	%r9, %r12
	cmovg	%r10, %r9
	cmovg	%r12, %r10

	# --- Bitonic sort on [rax, rcx, rdx, rdi, r11, r10, r9, r8] ---
	# (first half ascending, second half reversed = descending)
	# Stage 1: distance 4
	# (0,4)
	cmpq	%r11, %rax
	movq	%rax, %r12
	cmovg	%r11, %rax
	cmovg	%r12, %r11
	# (1,5)
	cmpq	%r10, %rcx
	movq	%rcx, %r12
	cmovg	%r10, %rcx
	cmovg	%r12, %r10
	# (2,6)
	cmpq	%r9, %rdx
	movq	%rdx, %r12
	cmovg	%r9, %rdx
	cmovg	%r12, %r9
	# (3,7)
	cmpq	%r8, %rdi
	movq	%rdi, %r12
	cmovg	%r8, %rdi
	cmovg	%r12, %r8

	# Stage 2: distance 2
	# (0,2)
	cmpq	%rdx, %rax
	movq	%rax, %r12
	cmovg	%rdx, %rax
	cmovg	%r12, %rdx
	# (1,3)
	cmpq	%rdi, %rcx
	movq	%rcx, %r12
	cmovg	%rdi, %rcx
	cmovg	%r12, %rdi
	# (4,6)
	cmpq	%r9, %r11
	movq	%r11, %r12
	cmovg	%r9, %r11
	cmovg	%r12, %r9
	# (5,7)
	cmpq	%r8, %r10
	movq	%r10, %r12
	cmovg	%r8, %r10
	cmovg	%r12, %r8

	# Stage 3: distance 1
	# (0,1)
	cmpq	%rcx, %rax
	movq	%rax, %r12
	cmovg	%rcx, %rax
	cmovg	%r12, %rcx
	# (2,3)
	cmpq	%rdi, %rdx
	movq	%rdx, %r12
	cmovg	%rdi, %rdx
	cmovg	%r12, %rdi
	# (4,5)
	cmpq	%r10, %r11
	movq	%r11, %r12
	cmovg	%r10, %r11
	cmovg	%r12, %r10
	# (6,7)
	cmpq	%r8, %r9
	movq	%r9, %r12
	cmovg	%r8, %r9
	cmovg	%r12, %r8

	# Store sorted result: rax, rcx, rdx, rdi, r11, r10, r9, r8
	movq	%rax,	0(%rsi)
	movq	%rcx,	8(%rsi)
	movq	%rdx,	16(%rsi)
	movq	%rdi,	24(%rsi)
	movq	%r11,	32(%rsi)
	movq	%r10,	40(%rsi)
	movq	%r9,	48(%rsi)
	movq	%r8,	56(%rsi)

	addq	$64, %rsi
	cmpq	%r13, %rsi
	jne	.Lsort8_loop

	popq	%r13
	popq	%r12
	ret
	.size sort8, . - sort8
