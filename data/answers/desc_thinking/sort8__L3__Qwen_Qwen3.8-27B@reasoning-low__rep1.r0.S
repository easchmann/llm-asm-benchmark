	.globl sort8
	.type sort8, @function

sort8:
	pushq %rbx
	pushq %r12
	testq %rdi, %rdi
	jz .Ldone

.Lloop:
	# Load 8 elements
	movq  0(%rsi), %rax
	movq  8(%rsi), %rbx
	movq 16(%rsi), %rcx
	movq 24(%rsi), %rdx
	movq 32(%rsi), %r8
	movq 40(%rsi), %r9
	movq 48(%rsi), %r10
	movq 56(%rsi), %r11

	# --- Sorting network for 8 elements (23 comparators) ---
	# Each cexch(rA, rB) makes rA=min, rB=max

	# Pass 1: (0,1) (2,3) (4,5) (6,7)
	movq %rax, %r12
	cmpq %rbx, %rax
	cmovg %rax, %rbx
	cmovge %r12, %rbx

	movq %rcx, %r12
	cmpq %rdx, %rcx
	cmovg %rcx, %rdx
	cmovge %r12, %rdx

	movq %r8, %r12
	cmpq %r9, %r8
	cmovg %r8, %r9
	cmovge %r12, %r9

	movq %r10, %r12
	cmpq %r11, %r10
	cmovg %r10, %r11
	cmovge %r12, %r11

	# Pass 2: (0,2) (1,3) (4,6) (5,7)
	movq %rax, %r12
	cmpq %rcx, %rax
	cmovg %rax, %rcx
	cmovge %r12, %rcx

	movq %rbx, %r12
	cmpq %rdx, %rbx
	cmovg %rbx, %rdx
	cmovge %r12, %rdx

	movq %r8, %r12
	cmpq %r10, %r8
	cmovg %r8, %r10
	cmovge %r12, %r10

	movq %r9, %r12
	cmpq %r11, %r9
	cmovg %r9, %r11
	cmovge %r12, %r11

	# Pass 3: (0,4) (1,5) (2,6) (3,7)
	movq %rax, %r12
	cmpq %r8, %rax
	cmovg %rax, %r8
	cmovge %r12, %r8

	movq %rbx, %r12
	cmpq %r9, %rbx
	cmovg %rbx, %r9
	cmovge %r12, %r9

	movq %rcx, %r12
	cmpq %r10, %rcx
	cmovg %rcx, %r10
	cmovge %r12, %r10

	movq %rdx, %r12
	cmpq %r11, %rdx
	cmovg %rdx, %r11
	cmovge %r12, %r11

	# Pass 4: (1,2) (3,4) (5,6)
	movq %rbx, %r12
	cmpq %rcx, %rbx
	cmovg %rbx, %rcx
	cmovge %r12, %rcx

	movq %rdx, %r12
	cmpq %r8, %rdx
	cmovg %rdx, %r8
	cmovge %r12, %r8

	movq %r9, %r12
	cmpq %r10, %r9
	cmovg %r9, %r10
	cmovge %r12, %r10

	# Pass 5: (0,1) (2,3) (4,5) (6,7)
	movq %rax, %r12
	cmpq %rbx, %rax
	cmovg %rax, %rbx
	cmovge %r12, %rbx

	movq %rcx, %r12
	cmpq %rdx, %rcx
	cmovg %rcx, %rdx
	cmovge %r12, %rdx

	movq %r8, %r12
	cmpq %r9, %r8
	cmovg %r8, %r9
	cmovge %r12, %r9

	movq %r10, %r12
	cmpq %r11, %r10
	cmovg %r10, %r11
	cmovge %r12, %r11

	# Pass 6: (1,2) (3,4) (5,6)
	movq %rbx, %r12
	cmpq %rcx, %rbx
	cmovg %rbx, %rcx
	cmovge %r12, %rcx

	movq %rdx, %r12
	cmpq %r8, %rdx
	cmovg %rdx, %r8
	cmovge %r12, %r8

	movq %r9, %r12
	cmpq %r10, %r9
	cmovg %r9, %r10
	cmovge %r12, %r10

	# Pass 7: (2,3)
	movq %rcx, %r12
	cmpq %rdx, %rcx
	cmovg %rcx, %rdx
	cmovge %r12, %rdx

	# Store back
	movq %rax,  0(%rsi)
	movq %rbx,  8(%rsi)
	movq %rcx, 16(%rsi)
	movq %rdx, 24(%rsi)
	movq %r8,  32(%rsi)
	movq %r9,  40(%rsi)
	movq %r10, 48(%rsi)
	movq %r11, 56(%rsi)

	# Advance to next group
	addq $64, %rsi
	subq $8, %rdi
	jnz .Lloop

.Ldone:
	popq %r12
	popq %rbx
	ret

	.size sort8, .-sort8
