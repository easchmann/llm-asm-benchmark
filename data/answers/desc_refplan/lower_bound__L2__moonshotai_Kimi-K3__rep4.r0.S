	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	testq	%rdx, %rdx
	jle	.Ldone			# nothing to do if q <= 0
.Lnext_key:
	movq	(%rcx), %r10		# r10 = key
	xorl	%r11d, %r11d		# lo = 0
	movq	%rdi, %rax		# hi = n
.Lsearch:
	cmpq	%rax, %r11
	jae	.Lstore			# exit when lo >= hi
	leaq	(%r11,%rax), %r9	# mid = lo + hi
	shrq	$1, %r9			# mid = (lo + hi) >> 1
	cmpq	%r10, (%rsi,%r9,8)
	jge	.Lmove_hi		# sorted[mid] >= key (signed)
	leaq	1(%r9), %r11		# sorted[mid] <  key: lo = mid + 1
	jmp	.Lsearch
.Lmove_hi:
	movq	%r9, %rax		# hi = mid
	jmp	.Lsearch
.Lstore:
	movq	%r11, (%r8)		# idx[t] = lo
	addq	$8, %rcx		# advance keys
	addq	$8, %r8			# advance idx
	subq	$1, %rdx
	jne	.Lnext_key
.Ldone:
	ret
	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
