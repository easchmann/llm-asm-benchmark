	.text
	.globl	lower_bound
	.type	lower_bound, @function
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
	testq	%rdx, %rdx
	je	.Lret
.Lnext_key:
	movq	(%rcx), %r10		# r10 = key
	xorl	%r11d, %r11d		# lo = 0
	movq	%rdi, %rax		# hi = n
.Lsearch:
	leaq	(%r11,%rax), %r9	# r9 = lo + hi
	shrq	%r9			# mid = (lo + hi) >> 1 (unsigned; no overflow)
	cmpq	(%rsi,%r9,8), %r10	# signed compare: key vs sorted[mid]
	jle	.Lgo_left		# key <= sorted[mid] -> hi = mid
	leaq	1(%r9), %r11		# sorted[mid] < key  -> lo = mid + 1
	jmp	.Lcheck
.Lgo_left:
	movq	%r9, %rax		# hi = mid
.Lcheck:
	cmpq	%rax, %r11		# lo < hi ?
	jb	.Lsearch
	movq	%r11, (%r8)		# *idx = lo
	addq	$8, %rcx		# keys++
	addq	$8, %r8			# idx++
	subq	$1, %rdx
	jne	.Lnext_key
.Lret:
	ret
	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
