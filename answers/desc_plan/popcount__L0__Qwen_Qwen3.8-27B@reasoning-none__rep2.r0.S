	.text
	.globl popcount
	.type popcount, @function
popcount:
	# rdi = n
	# rsi = a
	# rdx = counts

	# Save callee-saved registers we will use
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14

	movq %rsi, %r12      # r12 = base of a
	movq %rdx, %r13      # r13 = base of counts
	movq $0, %r14        # r14 = i = 0

.Lloop:
	cmpq %rdi, %r14
	jge .Ldone

	# Load a[i]
	movq (%r12, %r14, 8), %rax

	# Compute popcount
	popcnt %rax, %rax

	# Store to counts[i]
	movq %rax, (%r13, %r14, 8)

	# i++
	incq %r14
	jmp .Lloop

.Ldone:
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size popcount, .-popcount
