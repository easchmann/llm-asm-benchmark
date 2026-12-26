	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	# rdi = n, rsi = sorted, rdx = q
	# rcx = keys, r8 = idx

.Lnext_query:
	movq	(%rcx), %r9		# current key
	addq	$8, %rcx
	xorl	%r10d, %r10d		# lo = 0
	movq	%rdi, %r11		# hi = n

.Lsearch:
	cmpq	%r11, %r10
	jge	.Lstore_result		# while (lo < hi)

	movq	%r11, %rax
	subq	%r10, %rax		# hi - lo
	shrq	$1, %rax
	addq	%r10, %rax		# mid = lo + (hi - lo) / 2

	cmpq	%r9, (%rsi,%rax,8)
	jl	.Lset_lo		# sorted[mid] < key

	movq	%rax, %r11		# hi = mid
	jmp	.Lsearch

.Lset_lo:
	leaq	1(%rax), %r10		# lo = mid + 1
	jmp	.Lsearch

.Lstore_result:
	movq	%r10, (%r8)		# idx[t] = lo
	addq	$8, %r8
	decq	%rdx
	jnz	.Lnext_query

	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
