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
	#   rcx: keys pointer
	#   r8:  idx pointer
	#   rdx: remaining key count

.Lkey_loop:
	testq	%rdx, %rdx
	je	.Ldone

	movq	(%rcx), %r10		# key = *keys (temporarily in r10, will save n? No, n is rdi)
	# Actually let me re-think. n is in rdi. Let me save n in a register.
	# Let me use r10 for n, and use a different register for key.
	# Let me restart with clearer plan:
	#   rdi: n (but we need to preserve it across keys, so save in r10)
	#   rsi: sorted
	#   rdx: q (count)
	#   rcx: keys pointer
	#   r8: idx pointer
	#   r11: lo
	#   rax: hi
	#   r9: mid
	#   r12: current key

	# Let me redo this properly.
	# First, save n in r10.

	# I need to restart the whole thing. Let me write it cleanly.

	.size lower_bound, 0
	# This is getting messy. Let me just write the correct code.

	.text
	.globl lower_bound
	.type lower_bound, @function
lower_bound:
	# System V: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx
	# Save n in r10, use r12 for current key
	movq	%rdi, %r10

.Lkey_loop:
	testq	%rdx, %rdx
	je	.Ldone

	movq	(%rcx), %r12		# r12 = keys[t]
	movq	$0, %r11			# r11 = lo = 0
	movq	%r10, %rax		# rax = hi = n

.Lsearch:
	cmpq	%rax, %r11		# if lo >= hi, exit
	jge	.Lsearch_done

	# mid = lo + (hi - lo) / 2
	movq	%r11, %r9			# r9 = lo
	movq	%rax, %r11		# save hi in r11 temporarily? No...
	# Let me use: mid = lo + ((hi - lo) >> 1)
	# rax = hi, r11 = lo
	movq	%rax, %r9			# r9 = hi
	subq	%r11, %r9		# r9 = hi - lo
	shr	$1, %r9			# r9 = (hi - lo) / 2
	addq	%r11, %r9		# r9 = lo + (hi-lo)/2 = mid

	movq	(%rsi,%r9,8), %r11	# r11 = sorted[mid]
	cmpq	%r12, %r11		# compare sorted[mid] with key
	jl	.Lset_lo			# if sorted[mid] < key, lo = mid + 1

	# else: hi = mid
	movq	%r9, %rax			# hi = mid
	jmp	.Lsearch

.Lset_lo:
	addq	$1, %r9			# mid + 1
	movq	%r9, %r11		# lo = mid + 1
	jmp	.Lsearch

.Lsearch_done:
	movq	%r11, (%r8)		# idx[t] = lo

	addq	$8, %rcx			# next key
	addq	$8, %r8			# next idx
	decq	%rdx			# decrement count
	jmp	.Lkey_loop

.Ldone:
	ret
	.size lower_bound, .-lower_bound
