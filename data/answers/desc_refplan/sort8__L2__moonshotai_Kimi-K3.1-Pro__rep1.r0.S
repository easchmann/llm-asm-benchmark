	.text
	.globl	sort8
	.type	sort8, @function
	.p2align	4
sort8:
	# Convert the element count to a count of eight-element groups.
	shrq	$3, %rdi

.Lgroup:
	# Insertion sort of the eight elements at %rsi.
	movl	$1, %ecx			# i = 1

.Louter:
	movq	(%rsi,%rcx,8), %rax		# key = a[i]
	leaq	-1(%rcx), %rdx			# j = i - 1

.Linner:
	testq	%rdx, %rdx
	js	.Lplace				# j < 0

	movq	(%rsi,%rdx,8), %r8		# a[j]
	cmpq	%rax, %r8
	jle	.Lplace				# stop if a[j] <= key (signed)

	movq	%r8, 8(%rsi,%rdx,8)		# a[j+1] = a[j]
	decq	%rdx
	jmp	.Linner

.Lplace:
	movq	%rax, 8(%rsi,%rdx,8)		# a[j+1] = key

	incq	%rcx
	cmpq	$8, %rcx
	jl	.Louter

	addq	$64, %rsi
	decq	%rdi
	jnz	.Lgroup

	ret
	.size	sort8, .-sort8

	.section	.note.GNU-stack,"",@progbits
