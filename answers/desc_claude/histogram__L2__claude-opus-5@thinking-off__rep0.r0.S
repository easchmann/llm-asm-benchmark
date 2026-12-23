	.text
	.globl	histogram
	.type	histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist

histogram:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12

	movq	%rdx, %r8		# r8 = nbins
	movq	%rcx, %r9		# r9 = hist

# ---------------------------------------------------------------
# Step 1: zero the histogram array (nbins longs = 8*nbins bytes)
# ---------------------------------------------------------------
	xorq	%rax, %rax		# byte index into hist
	movq	%r8, %r10
	shlq	$3, %r10		# r10 = total bytes = 8*nbins

	cmpq	$32, %r10
	jb	.Lzero_tail

	pxor	%xmm0, %xmm0
	movq	%r10, %r11
	andq	$-32, %r11		# r11 = bytes to clear in 32-byte chunks
.Lzero_loop32:
	movups	%xmm0, (%r9,%rax)
	movups	%xmm0, 16(%r9,%rax)
	addq	$32, %rax
	cmpq	%r11, %rax
	jb	.Lzero_loop32

.Lzero_tail:
	cmpq	%r10, %rax
	jae	.Lzero_done
.Lzero_tail_loop:
	movq	$0, (%r9,%rax)
	addq	$8, %rax
	cmpq	%r10, %rax
	jb	.Lzero_tail_loop
.Lzero_done:

# ---------------------------------------------------------------
# Step 2: accumulate
# ---------------------------------------------------------------
	testq	%rdi, %rdi
	jle	.Ldone

	xorq	%rax, %rax		# i = 0

	movq	%rdi, %r10
	andq	$-4, %r10		# r10 = n & ~3
	jz	.Lacc_tail

.Lacc_loop4:
	movq	(%rsi,%rax,8), %rbx
	movq	8(%rsi,%rax,8), %rbp
	movq	16(%rsi,%rax,8), %r11
	movq	24(%rsi,%rax,8), %r12

	incq	(%r9,%rbx,8)
	incq	(%r9,%rbp,8)
	incq	(%r9,%r11,8)
	incq	(%r9,%r12,8)

	addq	$4, %rax
	cmpq	%r10, %rax
	jb	.Lacc_loop4

.Lacc_tail:
	cmpq	%rdi, %rax
	jae	.Ldone
.Lacc_tail_loop:
	movq	(%rsi,%rax,8), %rbx
	incq	(%r9,%rbx,8)
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Lacc_tail_loop

.Ldone:
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
