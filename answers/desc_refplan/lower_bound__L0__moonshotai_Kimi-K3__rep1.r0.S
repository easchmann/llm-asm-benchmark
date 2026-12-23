	.text
	.globl	lower_bound
	.type	lower_bound, @function

# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#
# System V arguments:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Register use inside:
#   rdx = remaining number of keys (counts down to 0)
#   rcx = pointer to current key, advances by 8
#   r8  = pointer to current idx slot, advances by 8
#   r10 = current key
#   r11 = lo
#   rax = hi
#   r9  = mid
#
# Only caller-saved registers are used; nothing is saved/restored.

lower_bound:
	testq	%rdx, %rdx
	jle	.Ldone			# nothing to do if q <= 0 (q >= 1 per contract)

.Louter:
	movq	(%rcx), %r10		# r10 = keys[t]
	xorl	%r11d, %r11d		# lo = 0
	movq	%rdi, %rax		# hi = n

.Lsearch:
	cmpq	%rax, %r11		# lo - hi
	jge	.Lstore			# exit when lo >= hi

	movq	%rax, %r9
	subq	%r11, %r9		# r9 = hi - lo  (> 0 here)
	shrq	$1, %r9			# r9 = (hi - lo) / 2  (non-negative, shr ok)
	addq	%r11, %r9		# r9 = mid = lo + (hi - lo) / 2

	cmpq	%r10, (%rsi,%r9,8)	# sorted[mid] - key (signed)
	jl	.Lgo_right		# sorted[mid] < key  ->  lo = mid + 1

	movq	%r9, %rax		# else hi = mid
	jmp	.Lsearch

.Lgo_right:
	leaq	1(%r9), %r11		# lo = mid + 1
	jmp	.Lsearch

.Lstore:
	movq	%r11, (%r8)		# idx[t] = lo
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jnz	.Louter

.Ldone:
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
