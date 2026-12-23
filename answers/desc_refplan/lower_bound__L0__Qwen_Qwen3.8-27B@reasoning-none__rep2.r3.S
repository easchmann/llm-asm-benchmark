	.text
	.globl lower_bound
	.type lower_bound, @function
lower_bound:
	# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
	#
	# We use:
	#   rsi: sorted (callee-saved? No, rsi is callee-saved in System V? 
	#        Actually: rdi, rsi, rdx, rcx, r8, r9, r10, r11 are caller-saved.
	#        r12-r15 are callee-saved.
	#        Wait, let me double-check the System V AMD64 ABI:
	#        Caller-saved: rax, rcx, rdx, rsi, rdi, r8, r9, r10, r11
	#        Callee-saved: r12, r13, r14, r15, rbx, rbp, rsp
	#
	# So rsi, rdi, rdx, rcx, r8 are all caller-saved. We can freely use them.
	# But we need to preserve n across the key loop. n arrives in rdi.
	# rdi is caller-saved, so we can't assume it's preserved by the caller,
	# but we can move it to a callee-saved register if we save/restore,
	# OR we can just use a caller-saved register and be careful.
	#
	# Since we're not calling any other functions, we can use any register
	# as long as we don't clobber something we need. Let me reconsider.
	#
	# The plan said to use r15 (callee-saved) for n, which requires saving
	# and restoring r15. That's fine but adds overhead. Alternatively, we can
	# just use a caller-saved register for n since we don't make any calls.
	#
	# Let me restructure: use r12 for n (callee-saved, must save/restore)
	# OR just use a caller-saved register and be done with it.
	#
	# Actually, the simplest fix: just use a caller-saved register for n.
	# Let's use r10 for n, and use other registers for the binary search.
	#
	# Register allocation:
	#   r10: n (stored once at start)
	#   r11: lo
	#   rax: hi
	#   r9:  mid
	#   rsi: sorted (unchanged throughout)
	#   r12: key (current key being searched)
	#   rcx: keys pointer
	#   r8:  idx pointer
	#   rdx: remaining key count
	#
	# All of these are caller-saved, so no save/restore needed.

	movq	%rdi, %r10		# r10 = n

.Lkey_loop:
	testq	%rdx, %rdx
	je	.Ldone

	movq	(%rcx), %r12		# key = *keys
	movq	$0, %r11			# lo = 0
	movq	%r10, %rax		# hi = n

.Lsearch:
	cmpq	%rax, %r11		# lo < hi?
	jge	.Lsearch_done

	# mid = lo + (hi - lo) / 2
	# Save lo temporarily
	movq	%r11, %r9			# r9 = lo
	subq	%r11, %rax		# rax = hi - lo
	shr	$1, %rax			# rax = (hi - lo) / 2
	addq	%r9, %rax		# rax = mid = lo + (hi-lo)/2

	movq	(%rsi,%rax,8), %r9	# sorted[mid]
	cmpq	%r12, %r9		# sorted[mid] < key?
	jb	.Lset_lo
	# lo = mid + 1
	addq	$1, %rax
	movq	%rax, %r11
	jmp	.Lsearch

.Lset_lo:
	# hi = mid
	movq	%rax, %rax		# rax already holds mid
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
