	.text
	.globl	sort8
	.type	sort8, @function
sort8:
	# rdi = n / 8 (the number of groups), rsi = current group
	shrq	$3, %rdi

.Lgroup:
	movq	$1, %rcx		# i = 1

.Louter:
	movq	(%rsi,%rcx,8), %rax	# key = a[i]
	leaq	-1(%rcx), %rdx		# j = i - 1

.Linner:
	testq	%rdx, %rdx
	js	.Linsert		# stop when j < 0

	movq	(%rsi,%rdx,8), %r8	# r8 = a[j]
	cmpq	%rax, %r8
	jle	.Linsert		# stop when a[j] <= key (signed)

	movq	%r8, 8(%rsi,%rdx,8)	# a[j + 1] = a[j]
	decq	%rdx
	jmp	.Linner

.Linsert:
	movq	%rax, 8(%rsi,%rdx,8)	# a[j + 1] = key
	incq	%rcx
	cmpq	$8, %rcx
	jne	.Louter

	addq	$64, %rsi		# advance to the next group
	decq	%rdi
	jne	.Lgroup

	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
