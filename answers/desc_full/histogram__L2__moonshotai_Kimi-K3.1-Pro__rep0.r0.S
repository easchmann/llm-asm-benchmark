	.text
	.globl	histogram
	.type	histogram, @function
histogram:
	# rdi = n, rsi = data, rdx = nbins, rcx = hist
	movq	%rcx, %r8		# Preserve hist base address.
	movq	%rdx, %r9		# Number of bins left to clear.
	movq	%rcx, %r10		# Clearing pointer.

	pxor	%xmm0, %xmm0

	# Clear four bins (32 bytes) per iteration.
	cmpq	$4, %r9
	jb	.Lzero_tail
.Lzero_vectors:
	movdqu	%xmm0, 0(%r10)
	movdqu	%xmm0, 16(%r10)
	addq	$32, %r10
	subq	$4, %r9
	cmpq	$4, %r9
	jae	.Lzero_vectors

.Lzero_tail:
	testq	%r9, %r9
	jz	.Lzero_done
.Lzero_tail_loop:
	movq	$0, (%r10)
	addq	$8, %r10
	decq	%r9
	jne	.Lzero_tail_loop

.Lzero_done:
	# Process four input elements per iteration.
	cmpq	$4, %rdi
	jb	.Laccumulate_tail
.Laccumulate_four:
	movq	0(%rsi), %rax
	movq	8(%rsi), %rdx
	movq	16(%rsi), %rcx
	movq	24(%rsi), %r9

	incq	(%r8,%rax,8)
	incq	(%r8,%rdx,8)
	incq	(%r8,%rcx,8)
	incq	(%r8,%r9,8)

	addq	$32, %rsi
	subq	$4, %rdi
	cmpq	$4, %rdi
	jae	.Laccumulate_four

.Laccumulate_tail:
	testq	%rdi, %rdi
	jz	.Ldone
.Laccumulate_tail_loop:
	movq	(%rsi), %rax
	incq	(%r8,%rax,8)
	addq	$8, %rsi
	decq	%rdi
	jne	.Laccumulate_tail_loop

.Ldone:
	ret
	.size	histogram, .-histogram

	.section	.note.GNU-stack,"",@progbits
