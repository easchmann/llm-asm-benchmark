	.text
	.globl lower_bound
	.type lower_bound, @function
lower_bound:
	# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	# Save n in a callee-saved register
	movq	%rdi, %r15		# r15 = n (callee-saved)

.Lkey_loop:
	testq	%rdx, %rdx
	je	.Ldone

	movq	(%rcx), %r10		# key = *keys
	movq	$0, %r11			# lo = 0
	movq	%r15, %rax		# hi = n

.Lsearch:
	cmpq	%rax, %r11		# lo < hi?
	jge	.Lsearch_done
	# mid = lo + (hi - lo) / 2
	subq	%r11, %rax		# rax = hi - lo
	shr	$1, %rax		# rax = (hi - lo) / 2
	addq	%r11, %rax		# rax = mid = lo + (hi-lo)/2
	movq	(%rsi,%rax,8), %r9	# sorted[mid]
	cmpq	%r10, %r9		# sorted[mid] < key?
	jae	.Lset_hi
	# lo = mid + 1
	addq	$1, %rax
	movq	%rax, %r11
	jmp	.Lsearch
.Lset_hi:
	# hi = mid
	movq	%rax, %rax		# rax already holds mid
	movq	%rax, %rax		# (no-op, just to make it clear)
	# Actually we need to set hi = mid, so rax = mid
	jmp	.Lsearch
.Lsearch_done:
	movq	%r11, (%r8)		# idx[t] = lo

	# advance to next key
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jmp	.Lkey_loop

.Ldone:
	ret
	.size lower_bound, .-lower_bound
