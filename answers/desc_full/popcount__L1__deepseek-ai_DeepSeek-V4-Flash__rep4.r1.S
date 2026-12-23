	.text
	.globl popcount
	.type popcount, @function

popcount:
	# System V calling convention:
	# rdi = n, rsi = a, rdx = counts
	
	# Save callee-saved registers we use
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r8    # remaining count
	xorl %r9d, %r9d   # index (not needed, we'll use pointers directly)

.Lloop:
	testq %r8, %r8
	jz .Ldone

	# Process one element
	movq (%rsi), %rax
	popcntq %rax, %rax
	movq %rax, (%rdx)

	addq $8, %rsi
	addq $8, %rdx
	decq %r8
	jmp .Lloop

.Ldone:
	# Restore callee-saved registers
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret

	.size popcount, .-popcount
