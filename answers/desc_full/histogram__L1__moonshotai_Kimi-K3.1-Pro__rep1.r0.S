	.text
	.globl	histogram
	.type	histogram, @function

histogram:
	# System V arguments:
	#   rdi = n, rsi = data, rdx = nbins, rcx = hist
	movq	%rdi, %r8		# r8 = number of data elements remaining
	movq	%rcx, %r9		# r9 = hist base address

	# Zero hist[0..nbins-1].
	movq	%rdx, %rcx		# element count for rep stosq
	movq	%r9, %rdi		# destination
	xorl	%eax, %eax		# 64-bit zero value
	rep stosq

	# Process four data elements per iteration.
	cmpq	$4, %r8
	jb	.Ltail

.Lloop4:
	movq	0(%rsi), %rax
	incq	(%r9,%rax,8)
	movq	8(%rsi), %rax
	incq	(%r9,%rax,8)
	movq	16(%rsi), %rax
	incq	(%r9,%rax,8)
	movq	24(%rsi), %rax
	incq	(%r9,%rax,8)

	addq	$32, %rsi
	subq	$4, %r8
	cmpq	$4, %r8
	jae	.Lloop4

.Ltail:
	testq	%r8, %r8
	je	.Ldone

.Lloop1:
	movq	(%rsi), %rax
	incq	(%r9,%rax,8)
	addq	$8, %rsi
	decq	%r8
	jne	.Lloop1

.Ldone:
	ret

	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
