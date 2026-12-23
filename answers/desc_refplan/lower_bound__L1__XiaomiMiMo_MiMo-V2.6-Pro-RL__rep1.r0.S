/*
 * void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx);
 *
 * System V ABI:  rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
 *
 * For every query key, a classic binary search over `sorted` finds the
 * smallest index i in [0, n] with i == n or sorted[i] >= key.
 * Comparisons are signed; only caller-saved registers are used and no
 * calls are made, so nothing needs to be saved or restored.
 */

	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
.Lquery:
	testq	%rdx, %rdx		# while (q remaining > 0)
	jz	.Ldone

	movq	(%rcx), %r10		# r10 = keys[t]
	xorl	%r11d, %r11d		# lo = 0
	movq	%rdi, %rax		# hi = n

.Lsearch:
	cmpq	%rax, %r11		# lo - hi
	jge	.Lanswer		# lo >= hi  ->  search finished

	movq	%rax, %r9		# mid = lo + (hi - lo) / 2
	subq	%r11, %r9		# (no overflow possible)
	shrq	%r9
	addq	%r11, %r9

	cmpq	%r10, (%rsi,%r9,8)	# sorted[mid] - key  (signed)
	jl	.Lright			# sorted[mid] < key -> lo = mid + 1
	movq	%r9, %rax		# else               -> hi = mid
	jmp	.Lsearch

.Lright:
	incq	%r11			# lo = mid + 1
	jmp	.Lsearch

.Lanswer:
	movq	%r11, (%r8)		# idx[t] = lo
	addq	$8, %rcx		# keys++
	addq	$8, %r8			# idx++
	decq	%rdx			# q--
	jmp	.Lquery

.Ldone:
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
