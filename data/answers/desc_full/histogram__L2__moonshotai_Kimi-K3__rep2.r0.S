	.text
	.globl	histogram
	.type	histogram, @function
# void histogram(long n, const long *data, long nbins, long *hist)
#   rdi = n
#   rsi = data
#   rdx = nbins
#   rcx = hist
histogram:
	# ---- Zero hist[0 .. nbins-1] (rep stosq) ----
	movq	%rcx, %r9		# r9 = hist
	movq	%rdi, %r8		# r8 = n
	movq	%rdx, %rcx		# rcx = nbins (element count)
	movq	%r9, %rdi		# rdi = destination
	xorl	%eax, %eax		# fill value = 0
	rep stosq

	# ---- Count occurrences ----
	# nbins (rdx) is dead now; reuse rdx as the loop index i.
	movq	%r8, %rcx
	andq	$-4, %rcx		# rcx = n rounded down to a multiple of 4
	xorl	%edx, %edx		# i = 0

	# Main loop: 4 elements per iteration.
.Lmain:
	cmpq	%rcx, %rdx
	jge	.Ltail
	movq	(%rsi,%rdx,8), %rax
	incq	(%r9,%rax,8)
	movq	8(%rsi,%rdx,8), %rax
	incq	(%r9,%rax,8)
	movq	16(%rsi,%rdx,8), %rax
	incq	(%r9,%rax,8)
	movq	24(%rsi,%rdx,8), %rax
	incq	(%r9,%rax,8)
	addq	$4, %rdx
	jmp	.Lmain

	# Tail loop: remaining n % 4 elements.
.Ltail:
	cmpq	%r8, %rdx
	jge	.Ldone
	movq	(%rsi,%rdx,8), %rax
	incq	(%r9,%rax,8)
	incq	%rdx
	jmp	.Ltail

.Ldone:
	ret
	.size	histogram, .-histogram
	.section	.note.GNU-stack,"",@progbits
