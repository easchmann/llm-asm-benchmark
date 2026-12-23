	.text
	.globl histogram
	.type histogram, @function

histogram:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rsi, %r12		# r12 = data
	movq	%rcx, %r13		# r13 = hist
	movq	%rdx, %r14		# r14 = nbins (unused)
	movq	%rdi, %r15		# r15 = n

	movq	$0, %rbx		# rbx = 0 (index into data)
	movq	$0, %r8		# r8 = loop counter (0..n-1)

	.cfi_adjust_cfa_offset 8
	.cfi_adjust_cfa_offset 8
	.cfi_adjust_cfa_offset 8
	.cfi_adjust_cfa_offset 8
	.cfi_adjust_cfa_offset 8
	.cfi_adjust_cfa_offset 8

loop:
	cmpq	%r15, %r8
	jge	.end

	# Load data[i]
	movq	(%r12, %r8, 8), %rax

	# hist[data[i]] += 1
	lea	(%r13, %rax, 8), %r9
	lock addq	$1, (%r9)

	incq	%r8
	jmp	loop

.end:
	leave
	ret

	.size histogram, .-histogram
