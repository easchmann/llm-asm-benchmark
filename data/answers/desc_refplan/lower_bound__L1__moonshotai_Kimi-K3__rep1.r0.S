	.text
	.globl	lower_bound
	.type	lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V calling convention:
#   rdi = n
#   rsi = sorted
#   rdx = q      (used as counter of remaining keys)
#   rcx = keys   (advanced by 8 per key)
#   r8  = idx    (advanced by 8 per key)
#
# Internal registers (all caller-saved, nothing to save):
#   r10 = current key
#   r11 = lo
#   rax = hi
#   r9  = mid
lower_bound:
	testq	%rdx, %rdx
	jle	.Lret			# nothing to do (q >= 1 per spec, kept for safety)

.Lquery:
	movq	(%rcx), %r10		# r10 = key = keys[t]
	xorl	%r11d, %r11d		# lo = 0
	movq	%rdi, %rax		# hi = n

.Lsearch:
	cmpq	%rax, %r11		# lo vs hi
	jae	.Lfound			# lo >= hi: search complete
	leaq	(%r11,%rax), %r9	# r9 = lo + hi (cannot overflow: lo, hi <= n)
	shrq	$1, %r9			# mid = (lo + hi) >> 1
	cmpq	%r10, (%rsi,%r9,8)	# sorted[mid] vs key (signed)
	jl	.Lgo_right		# sorted[mid] < key  -> search [mid+1, hi)
	movq	%r9, %rax		# sorted[mid] >= key -> hi = mid
	jmp	.Lsearch

.Lgo_right:
	leaq	1(%r9), %r11		# lo = mid + 1
	jmp	.Lsearch

.Lfound:
	movq	%r11, (%r8)		# idx[t] = lo
	addq	$8, %rcx		# advance keys pointer
	addq	$8, %r8			# advance idx pointer
	decq	%rdx			# one fewer query
	jne	.Lquery

.Lret:
	ret

	.size	lower_bound, .-lower_bound
	.section .note.GNU-stack,"",@progbits
