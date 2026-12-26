	.globl prefix_sum
	.text

prefix_sum:
	# rdi = n, rsi = a, rdx = out
	# Save callee-saved registers
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15

	# Set up registers
	movq %rdi, %r14            # r14 = n
	movq %rsi, %r12            # r12 = a
	movq %rdx, %r13            # r13 = out
	xorl %ebp, %ebp            # sum = 0
	xorl %ebx, %ebx            # i = 0

.Lscalar_loop:
	cmpq %r14, %rbx
	jae .Ldone
	movq (%r12,%rbx,8), %rax
	addq %rax, %rbp
	movq %rbp, (%r13,%rbx,8)
	incq %rbx
	jmp .Lscalar_loop

.Ldone:
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret
