	.text
	.globl	lower_bound
	.type	lower_bound, @function

# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
# r10 = key, r11 = lo, rax = hi, r9 = mid
lower_bound:
.Lkey_loop:
	testq	%rdx, %rdx
	jle	.Ldone

	movq	(%rcx), %r10		# key = *keys
	xorq	%r11, %r11		# lo = 0
	movq	%rdi, %rax		# hi = n

.Lsearch:
	cmpq	%rax, %r11		# lo < hi ?
	jae	.Lstore
	leaq	(%r11,%rax), %r9
	shrq	$1, %r9			# mid = (lo + hi) >> 1
	cmpq	%r10, (%rsi,%r9,8)	# compare sorted[mid] with key (signed)
	jge	.Lmove_hi		# sorted[mid] >= key -> hi = mid
	leaq	1(%r9), %r11		# sorted[mid] <  key -> lo = mid + 1
	jmp	.Lsearch
.Lmove_hi:
	movq	%r9, %rax		# hi = mid
	jmp	.Lsearch

.Lstore:
	movq	%r11, (%r8)		# *idx = lo
	addq	$8, %rcx		# ++keys
	addq	$8, %r8			# ++idx
	subq	$1, %rdx		# --q
	jmp	.Lkey_loop

.Ldone:
	ret
	.size	lower_bound, .-lower_bound

	.section .note.GNU-stack,"",@progbits
