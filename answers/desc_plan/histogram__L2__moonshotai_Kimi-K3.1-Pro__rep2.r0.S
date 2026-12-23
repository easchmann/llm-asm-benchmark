	.text
	.globl	histogram
	.type	histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   RDI = n
#   RSI = data
#   RDX = nbins
#   RCX = hist

histogram:
	vpxor	%xmm0, %xmm0, %xmm0

	# R8 = nbins rounded down to a multiple of four.
	movq	%rdx, %r8
	andq	$-4, %r8

	# Clear hist in groups of four 64-bit elements.
	xorl	%eax, %eax
.Lclear_vector:
	cmpq	%r8, %rax
	jae	.Lclear_tail
	vmovdqu	%ymm0, (%rcx,%rax,8)
	addq	$4, %rax
	jmp	.Lclear_vector

	# Clear the remaining zero through three elements.
.Lclear_tail:
	cmpq	%rdx, %rax
	jae	.Laccumulate_setup
	movq	$0, (%rcx,%rax,8)
	incq	%rax
	jmp	.Lclear_tail

.Laccumulate_setup:
	xorl	%eax, %eax

	# For each data element, increment its corresponding histogram bin.
.Laccumulate:
	cmpq	%rdi, %rax
	jae	.Ldone
	movq	(%rsi,%rax,8), %r8
	incq	(%rcx,%r8,8)
	incq	%rax
	jmp	.Laccumulate

.Ldone:
	vzeroupper
	ret

	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
