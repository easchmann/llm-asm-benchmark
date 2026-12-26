	.text
	.globl	lower_bound
	.type	lower_bound, @function
lower_bound:
	# System V args:
	#   rdi = n  (>= 1)
	#   rsi = sorted
	#   rdx = q  (>= 1)
	#   rcx = keys
	#   r8  = idx
	# Scalars only; every register touched is caller-saved.

	testq	%rdx, %rdx
	jle	.Ldone

.Lkeyloop:
	movq	(%rcx), %r10		# r10 = keys[t]
	xorl	%r11d, %r11d		# lo = 0
	movq	%rdi, %rax		# hi = n

	# Binary search: invariant 0 <= lo <= hi <= n,
	# everything in [0, lo) is < key, everything in [hi, n) is >= key.
.Lsearch:
	cmpq	%rax, %r11		# flags = lo - hi
	jae	.Lsearch_done		# while (lo < hi)
	leaq	(%r11,%rax), %r9
	shrq	$1, %r9			# r9 = mid = (lo + hi) >> 1
					# (lo + hi >= 0, logical shift = floor)
	cmpq	%r10, (%rsi,%r9,8)	# flags = sorted[mid] - key (signed)
	jge	.Lset_hi		# sorted[mid] >= key  -> hi = mid
	leaq	1(%r9), %r11		# sorted[mid] <  key  -> lo = mid + 1
	jmp	.Lsearch
.Lset_hi:
	movq	%r9, %rax		# hi = mid
	jmp	.Lsearch

.Lsearch_done:
	movq	%r11, (%r8)		# idx[t] = lo (answer)
	addq	$8, %rcx		# next key
	addq	$8, %r8			# next output slot
	decq	%rdx
	jne	.Lkeyloop

.Ldone:
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
