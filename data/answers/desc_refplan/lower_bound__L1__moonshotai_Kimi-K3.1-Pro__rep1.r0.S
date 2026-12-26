	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
.Lkey_loop:
	movq	(%rcx), %r10		# r10 = current key
	xorl	%r11d, %r11d		# lo = 0
	movq	%rdi, %rax		# hi = n

.Lsearch_loop:
	cmpq	%rax, %r11
	jae	.Lsearch_done		# unsigned lo >= hi

	leaq	(%r11,%rax), %r9
	shrq	$1, %r9			# mid = (lo + hi) >> 1

	# Compare the key with sorted[mid], using a signed comparison.
	cmpq	(%rsi,%r9,8), %r10
	jg	.Lkey_is_greater	# sorted[mid] < key

	movq	%r9, %rax		# hi = mid
	jmp	.Lsearch_loop

.Lkey_is_greater:
	leaq	1(%r9), %r11		# lo = mid + 1
	jmp	.Lsearch_loop

.Lsearch_done:
	movq	%r11, (%r8)		# idx[t] = lo
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jnz	.Lkey_loop
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
