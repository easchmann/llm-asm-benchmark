	.text
	.globl lower_bound
	.type lower_bound, @function
lower_bound:
	# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	movq	%rdi, %rax		# save n in rax (hi)
	jmp	.Lkey_loop_check

.Lkey_loop_body:
	movq	(%rcx), %r10		# key = *keys
	movq	$0, %r11			# lo = 0
.Lsearch:
	cmpq	%rax, %r11		# lo < hi?
	jge	.Lsearch_done
	subq	%r11, %rax		# temp: rax = hi - lo
	shrq	%rax, 1
	addq	%r11, %rax		# rax = mid = lo + (hi-lo)/2
	movq	(%rsi,%rax,8), %r9	# sorted[mid]
	cmpq	%r10, %r9		# sorted[mid] < key?
	jae	.Lset_hi
	# lo = mid + 1
	addq	$1, %rax
	movq	%rax, %r11
	jmp	.Lsearch
.Lset_hi:
	movq	%rax, %rax		# hi = mid (rax already mid)
	jmp	.Lsearch
.Lsearch_done:
	movq	%r11, (%r8)		# idx[t] = lo
.Lkey_loop_check:
	testq	%rdx, %rdx
	je	.Ldone
	# advance to next key
	addq	$8, %rcx
	addq	$8, %r8
	# restore hi = n
	movq	%rdi, %rax
	decq	%rdx
	jmp	.Lkey_loop_body
.Ldone:
	ret
	.size lower_bound, .-lower_bound
