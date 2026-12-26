	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# void prefix_sum(long n, const long *a, long *out)
	# System V ABI:
	#   rdi = n
	#   rsi = a
	#   rdx = out

	pushq %rbp
	movq %rsp, %rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14

	movq %rdi, %r12      # n
	movq %rsi, %r13      # a
	movq %rdx, %r14      # out

	xorq %rbx, %rbx      # s = 0
	leaq (%r13, %r12, 8), %rax  # end of a (a + n)

.Lloop:
	cmpq %rax, %r13
	je .Ldone

	movq (%r13), %rcx
	addq %rcx, %rbx
	movq %rbx, (%r14)
	addq $8, %r13
	addq $8, %r14
	jmp .Lloop

.Ldone:
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret

	.size prefix_sum, .-prefix_sum
