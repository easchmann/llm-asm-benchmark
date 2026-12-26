	.text
	.globl	lower_bound
	.type	lower_bound, @function

# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
# Only caller-saved registers are used; no stack frame, no calls.

lower_bound:
	testq	%rdx, %rdx
	jle	.Ldone			# nothing to do if q <= 0

.Lkey_loop:
	movq	(%rcx), %r10		# r10 = key = keys[t]
	xorl	%r11d, %r11d		# r11 = lo = 0
	movq	%rdi, %rax		# rax = hi = n

.Lsearch:
	cmpq	%r11, %rax		# while (lo < hi)
	jle	.Lstore

	leaq	(%r11, %rax), %r9	# r9 = lo + hi
	shrq	%r9			# mid = (lo + hi) >> 1

	cmpq	%r10, (%rsi, %r9, 8)	# sorted[mid] ? key (signed)
	jge	.Lhi_moves		# sorted[mid] >= key -> hi = mid

	leaq	1(%r9), %r11		# lo = mid + 1
	jmp	.Lsearch

.Lhi_moves:
	movq	%r9, %rax		# hi = mid
	jmp	.Lsearch

.Lstore:
	movq	%r11, (%r8)		# idx[t] = lo
	addq	$8, %rcx		# keys++
	addq	$8, %r8			# idx++
	decq	%rdx
	jg	.Lkey_loop

.Ldone:
	ret

	.size	lower_bound, .-lower_bound

	.section .note.GNU-stack,"",@progbits
