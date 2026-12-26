	.text
	.globl	lower_bound
	.p2align 4
	.type	lower_bound, @function
lower_bound:
	# System V registers: rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	# r10 = key, r11 = lo, rax = hi, r9 = mid
	testq	%rdx, %rdx		# nothing to do if q == 0 (spec says q >= 1)
	jle	.Ldone

	.p2align 4
.Lkey_loop:
	movq	(%rcx), %r10		# r10 = keys[t]
	xorl	%r11d, %r11d		# lo = 0
	movq	%rdi, %rax		# hi = n

	.p2align 4
.Lsearch:
	cmpq	%rax, %r11		# lo - hi
	jae	.Lsearch_done		# while (lo < hi)
	leaq	(%r11,%rax), %r9	# lo + hi  (no overflow: 0 <= lo,hi <= n)
	shrq	%r9			# mid = (lo + hi) >> 1  (logical; mid < hi)
	cmpq	%r10, (%rsi,%r9,8)	# sorted[mid] - key      (signed compare)
	jl	.Lmove_lo		# sorted[mid] < key  ->  lo = mid + 1
	movq	%r9, %rax		# else hi = mid
	jmp	.Lsearch

.Lmove_lo:
	leaq	1(%r9), %r11		# lo = mid + 1
	jmp	.Lsearch

	.p2align 4
.Lsearch_done:
	movq	%r11, (%r8)		# idx[t] = lo
	leaq	8(%rcx), %rcx		# ++keys
	leaq	8(%r8), %r8		# ++idx
	decq	%rdx			# --q
	jnz	.Lkey_loop

.Ldone:
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
