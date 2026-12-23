	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	testq	%rdx, %rdx
	jle	.Lret			# nothing to do if q <= 0
.Lkey_loop:
	movq	(%rcx), %r10		# r10 = keys[t]
	xorl	%r11d, %r11d		# lo = 0
	movq	%rdi, %rax		# hi = n
.Lsearch:
	cmpq	%rax, %r11		# compare lo with hi
	jge	.Lstore			# exit when lo >= hi
	leaq	(%r11,%rax), %r9	# r9 = lo + hi (no overflow: both in [0, n])
	shrq	$1, %r9			# r9 = mid = (lo + hi) >> 1
	cmpq	%r10, (%rsi,%r9,8)	# compare sorted[mid] with key (signed)
	jl	.Lgo_right		# sorted[mid] < key  ->  lo = mid + 1
	movq	%r9, %rax		# otherwise hi = mid
	jmp	.Lsearch
.Lgo_right:
	leaq	1(%r9), %r11		# lo = mid + 1
	jmp	.Lsearch
.Lstore:
	movq	%r11, (%r8)		# idx[t] = lo
	addq	$8, %rcx		# next key
	addq	$8, %r8			# next output slot
	subq	$1, %rdx
	jne	.Lkey_loop
.Lret:
	ret
	.size	lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits
