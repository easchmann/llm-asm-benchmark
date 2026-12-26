	.text
	.globl	lower_bound
	.type	lower_bound, @function

# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx

lower_bound:
	testq	%rdx, %rdx
	jle	.Lreturn

.Lnext_key:
	movq	(%rcx), %r9		# key
	xorl	%r10d, %r10d		# lo = 0
	movq	%rdi, %r11		# hi = n

.Lsearch:
	cmpq	%r11, %r10
	je	.Lstore			# lo == hi

	movq	%r11, %rax
	subq	%r10, %rax
	shrq	$1, %rax
	addq	%r10, %rax		# mid = lo + (hi - lo) / 2

	cmpq	%r9, (%rsi,%rax,8)
	jge	.Lset_hi		# sorted[mid] >= key

	leaq	1(%rax), %r10		# lo = mid + 1
	jmp	.Lsearch

.Lset_hi:
	movq	%rax, %r11		# hi = mid
	jmp	.Lsearch

.Lstore:
	movq	%r10, (%r8)
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jne	.Lnext_key

.Lreturn:
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
