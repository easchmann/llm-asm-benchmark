	.text
	.globl lower_bound
	.type lower_bound, @function
lower_bound:
	# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	#
	# Register allocation:
	#   r10: n
	#   r11: lo
	#   rax: hi
	#   r9:  mid
	#   rsi: sorted (unchanged)
	#   r13: key (callee-saved, must save/restore)
	#   rcx: keys pointer
	#   r8:  idx pointer
	#   rdx: remaining key count

	pushq	%r13
	movq	%rdi, %r10		# r10 = n

.Lkey_loop:
	testq	%rdx, %rdx
	je	.Ldone

	movq	(%rcx), %r13		# key = *keys
	movq	$0, %r11			# lo = 0
	movq	%r10, %rax		# hi = n

.Lsearch:
	cmpq	%rax, %r11		# lo < hi?
	jge	.Lsearch_done

	# mid = lo + (hi - lo) / 2
	movq	%r11, %r9			# r9 = lo
	subq	%r11, %rax		# rax = hi - lo
	shr	$1, %rax			# rax = (hi - lo) / 2
	addq	%r9, %rax		# rax = mid = lo + (hi-lo)/2

	movq	(%rsi,%rax,8), %r9	# sorted[mid]
	cmpq	%r13, %r9		# sorted[mid] < key?
	jb	.Lset_lo			# if sorted[mid] < key, lo = mid + 1
	# else: hi = mid
	jmp	.Lsearch

.Lset_lo:
	# lo = mid + 1
	addq	$1, %rax
	movq	%rax, %r11
	jmp	.Lsearch

.Lsearch_done:
	movq	%r11, (%r8)		# idx[t] = lo

	# advance to next key
	addq	$8, %rcx
	addq	$8, %r8
	decq	%rdx
	jmp	.Lkey_loop

.Ldone:
	popq	%r13
	ret
	.size lower_bound, .-lower_bound
