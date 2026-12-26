	.text
	.globl histogram
	.type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist

histogram:
	push	%rbx
	push	%rbp
	push	%r12

	# ---- zero the histogram ----
	xor	%rax, %rax			# index
	mov	%rdx, %r8			# nbins
	mov	%rdx, %r9
	and	$-4, %r9			# nbins rounded down to multiple of 4
	pxor	%xmm0, %xmm0
	test	%r9, %r9
	jle	.Lzero_tail
.Lzero_loop:
	movdqu	%xmm0, (%rcx,%rax,8)
	movdqu	%xmm0, 16(%rcx,%rax,8)
	add	$4, %rax
	cmp	%r9, %rax
	jb	.Lzero_loop
.Lzero_tail:
	cmp	%r8, %rax
	jae	.Lzero_done
.Lzero_tail_loop:
	movq	$0, (%rcx,%rax,8)
	inc	%rax
	cmp	%r8, %rax
	jb	.Lzero_tail_loop
.Lzero_done:

	# ---- accumulate ----
	test	%rdi, %rdi
	jle	.Ldone

	mov	%rdi, %r9
	and	$-4, %r9			# n rounded down to multiple of 4
	xor	%rax, %rax			# i
	test	%r9, %r9
	jle	.Lacc_tail

.Lacc_loop:
	mov	(%rsi,%rax,8), %r8
	mov	8(%rsi,%rax,8), %r10
	mov	16(%rsi,%rax,8), %r11
	mov	24(%rsi,%rax,8), %rbx

	# handle potential aliasing of identical indices by sequential
	# dependent updates (each read happens after the previous write)
	incq	(%rcx,%r8,8)
	incq	(%rcx,%r10,8)
	incq	(%rcx,%r11,8)
	incq	(%rcx,%rbx,8)

	add	$4, %rax
	cmp	%r9, %rax
	jb	.Lacc_loop

.Lacc_tail:
	cmp	%rdi, %rax
	jae	.Ldone
.Lacc_tail_loop:
	mov	(%rsi,%rax,8), %r8
	incq	(%rcx,%r8,8)
	inc	%rax
	cmp	%rdi, %rax
	jb	.Lacc_tail_loop

.Ldone:
	pop	%r12
	pop	%rbp
	pop	%rbx
	ret

	.size histogram, .-histogram
	.section .note.GNU-stack,"",@progbits
