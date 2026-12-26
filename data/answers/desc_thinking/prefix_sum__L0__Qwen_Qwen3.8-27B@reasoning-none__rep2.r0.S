	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	# System V calling convention for x86-64:
	# arg1 (n)    in %rdi
	# arg2 (a)    in %rsi
	# arg3 (out)  in %rdx

	movq	%rdi, %rcx		# save n in rcx
	leaq	0(%rsi), %r8		# r8 = pointer to a
	leaq	0(%rdx), %r9		# r9 = pointer to out
	movq	$0, %rax		# rax = running sum s

.Lloop:
	cmpq	$0, %rcx
	je	.Ldone
	movq	(%r8), %r10
	addq	%r10, %rax
	movq	%rax, (%r9)
	addq	$8, %r8
	addq	$8, %r9
	decq	%rcx
	jmp	.Lloop

.Ldone:
	ret

	.size prefix_sum, .-prefix_sum
