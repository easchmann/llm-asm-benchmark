	.text
	.globl	lower_bound
	.type	lower_bound, @function

# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
#
# System V arguments:
#   rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Register use (all caller-saved, no saves needed):
#   r10 = current key
#   r11 = lo, rax = hi, r9 = mid
#   rcx, r8 advance by 8 per key; rdx counts remaining keys.

lower_bound:
	testq	%rdx, %rdx
	je	.Ldone			# no keys (q >= 1 per spec, guard anyway)

.Lkey_loop:
	movq	(%rcx), %r10		# r10 = keys[t]
	xorl	%r11d, %r11d		# lo = 0
	movq	%rdi, %rax		# hi = n

.Lsearch_loop:
	cmpq	%rax, %r11		# lo - hi
	jge	.Lsearch_done		# exit when lo >= hi
	leaq	(%r11, %rax), %r9
	shrq	$1, %r9			# mid = (lo + hi) >> 1 (no overflow possible)
	cmpq	(%rsi, %r9, 8), %r10	# key - sorted[mid]  (signed)
	jg	.Lmove_lo		# sorted[mid] < key  =>  go right
	movq	%r9, %rax		# else hi = mid (keeps first match on ties)
	jmp	.Lsearch_loop

.Lmove_lo:
	leaq	1(%r9), %r11		# lo = mid + 1
	jmp	.Lsearch_loop

.Lsearch_done:
	movq	%r11, (%r8)		# idx[t] = lo  (in 0..n)
	addq	$8, %rcx		# next key
	addq	$8, %r8			# next output slot
	decq	%rdx
	jne	.Lkey_loop

.Ldone:
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
