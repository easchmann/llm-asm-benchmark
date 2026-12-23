	.file	"prefix_sum.S"
	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# rdi = n, rsi = a, rdx = out
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r12	# save
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12	# n
	movq	%rsi, %r14	# a pointer
	movq	%rdx, %r15	# out pointer
	movq	$0, %r13	# i = 0
	movq	$0, %r8	# s = 0

	# Main unrolled loop: while (i + 4 <= n)
	# i.e., while r13 + 4 <= r12
.Lmain_loop_test:
	# compute r13 + 4 and compare to r12
	leaq	4(%r13), %rax
	cmpq	%r12, %rax
	jg	.Ltail_loop	# if r13+4 > n, go to tail

	# Process 4 elements
	# k=0
	movq	(%r14), %rax
	addq	%rax, %r8
	movq	%r8, (%r15)
	# k=1
	movq	8(%r14), %rax
	addq	%rax, %r8
	movq	%r8, 8(%r15)
	# k=2
	movq	16(%r14), %rax
	addq	%rax, %r8
	movq	%r8, 16(%r15)
	# k=3
	movq	24(%r14), %rax
	addq	%rax, %r8
	movq	%r8, 24(%r15)

	# advance
	addq	$4, %r13
	addq	$32, %r14
	addq	$32, %r15
	jmp	.Lmain_loop_test

.Ltail_loop:
	# while (i < n)
	cmpq	%r12, %r13
	jge	.Ldone	# if i >= n, done

	movq	(%r14), %rax
	addq	%rax, %r8
	movq	%r8, (%r15)
	addq	$1, %r13
	addq	$8, %r14
	addq	$8, %r15
	jmp	.Ltail_loop

.Ldone:
	# restore callee-saved registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	ret
	.size	prefix_sum, .-prefix_sum
	.ident	"GCC: (Ubuntu) 12.0.0"
	.section	.note.GNU-stack,"",@progbits
