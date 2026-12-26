	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# rdi = n
	# rsi = a (const long *)
	# rdx = out (long *)

	# Save callee-saved registers
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	movq %rdi, %r15    # r15 = n (remaining count)
	movq %rsi, %r12    # r12 = a
	movq %rdx, %r13    # r13 = out
	movq $0, %r14      # r14 = carry (sum so far)

.Lloop:
	cmpq $0, %r15
	jle .Ldone

	# Load a[i]
	movq (%r12), %rax

	# carry += a[i]
	addq %rax, %r14

	# out[i] = carry
	movq %r14, (%r13)

	# Advance pointers
	addq $8, %r12
	addq $8, %r13

	# Decrement n
	decq %r15

	jmp .Lloop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	ret

	.size prefix_sum, .-prefix_sum
