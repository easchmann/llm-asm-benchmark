	.text
	.globl histogram
	.type histogram, @function

histogram:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r12		# r12 = data pointer
	movq	%rcx, %r13		# r13 = hist pointer
	movq	%rdx, %r14		# r14 = nbins (not used in loop)
	movq	%rdi, %r15		# r15 = n

	xorl	%eax, %eax		# rbx = 0, also zero out rax
	movq	%rbx, %rbx		# rbx = 0 (loop index)

	cmpq	$0, %r15
	jle	.Ldone

.Lloop:
	movq	(%r12, %rbx, 8), %rax	# rax = data[rbx]
	lea	(%r13, %rax, 8), %r8	# r8 = &hist[rax]
	movq	(%r8), %rcx
	addq	$1, %rcx
	movq	%rcx, (%r8)

	incq	%rbx
	decq	%r15
	jne	.Lloop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret

	.size histogram, .-histogram
