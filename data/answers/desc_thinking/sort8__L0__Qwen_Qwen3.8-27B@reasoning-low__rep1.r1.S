	.text
.globl sort8
.type sort8, @function

sort8:
	push %rbx
	push %r12

	# rcx = n / 8 (number of groups)
	movq %rdi, %rcx
	shr $3, %rcx

.loop:
	# Load 8 elements
	movq (%rsi), %rax
	movq 8(%rsi), %rbx
	movq 16(%rsi), %rdi
	movq 24(%rsi), %rdx
	movq 32(%rsi), %r8
	movq 40(%rsi), %r9
	movq 48(%rsi), %r10
	movq 56(%rsi), %r11

	# --- Sorting network: 19 compare-exchanges ---
	# reg mapping: v[0]=rax, v[1]=rbx, v[2]=rdi, v[3]=rdx
	#               v[4]=r8,  v[5]=r9,  v[6]=r10, v[7]=r11

	# 1: (0,1)
	cmpq %rbx, %rax
	movq %rax, %r12
	cmovgq %rbx, %rax
	cmovgq %r12, %rbx

	# 2: (2,3)
	cmpq %rdx, %rdi
	movq %rdi, %r12
	cmovgq %rdx, %rdi
	cmovgq %r12, %rdx

	# 3: (4,5)
	cmpq %r9, %r8
	movq %r8, %r12
	cmovgq %r9, %r8
	cmovgq %r12, %r9

	# 4: (6,7)
	cmpq %r11, %r10
	movq %r10, %r12
	cmovgq %r11, %r10
	cmovgq %r12, %r11

	# 5: (0,2)
	cmpq %rdi, %rax
	movq %rax, %r12
	cmovgq %rdi, %rax
	cmovgq %r12, %rdi

	# 6: (1,3)
	cmpq %rdx, %rbx
	movq %rbx, %r12
	cmovgq %rdx, %rbx
	cmovgq %r12, %rdx

	# 7: (4,6)
	cmpq %r10, %r8
	movq %r8, %r12
	cmovgq %r10, %r8
	cmovgq %r12, %r10

	# 8: (5,7)
	cmpq %r11, %r9
	movq %r9, %r12
	cmovgq %r11, %r9
	cmovgq %r12, %r11

	# 9: (1,2)
	cmpq %rdi, %rbx
	movq %rbx, %r12
	cmovgq %rdi, %rbx
	cmovgq %r12, %rdi

	# 10: (5,6)
	cmpq %r10, %r9
	movq %r9, %r12
	cmovgq %r10, %r9
	cmovgq %r12, %r10

	# 11: (0,4)
	cmpq %r8, %rax
	movq %rax, %r12
	cmovgq %r8, %rax
	cmovgq %r12, %r8

	# 12: (3,7)
	cmpq %r11, %rdx
	movq %rdx, %r12
	cmovgq %r11, %rdx
	cmovgq %r12, %r11

	# 13: (1,5)
	cmpq %r9, %rbx
	movq %rbx, %r12
	cmovgq %r9, %rbx
	cmovgq %r12, %r9

	# 14: (2,6)
	cmpq %r10, %rdi
	movq %rdi, %r12
	cmovgq %r10, %rdi
	cmovgq %r12, %r10

	# 15: (1,4)
	cmpq %r8, %rbx
	movq %rbx, %r12
	cmovgq %r8, %rbx
	cmovgq %r12, %r8

	# 16: (3,6)
	cmpq %r10, %rdx
	movq %rdx, %r12
	cmovgq %r10, %rdx
	cmovgq %r12, %r10

	# 17: (2,4)
	cmpq %r8, %rdi
	movq %rdi, %r12
	cmovgq %r8, %rdi
	cmovgq %r12, %r8

	# 18: (3,5)
	cmpq %r9, %rdx
	movq %rdx, %r12
	cmovgq %r9, %rdx
	cmovgq %r12, %r9

	# 19: (3,4)
	cmpq %r8, %rdx
	movq %rdx, %r12
	cmovgq %r8, %rdx
	cmovgq %r12, %r8

	# Store 8 elements
	movq %rax, (%rsi)
	movq %rbx, 8(%rsi)
	movq %rdi, 16(%rsi)
	movq %rdx, 24(%rsi)
	movq %r8, 32(%rsi)
	movq %r9, 40(%rsi)
	movq %r10, 48(%rsi)
	movq %r11, 56(%rsi)

	# Advance to next group
	addq $64, %rsi
	decq %rcx
	jnz .loop

	popq %r12
	popq %rbx
	ret

.size sort8, . - sort8
	.section .note.GNU-stack,"",@progbits
