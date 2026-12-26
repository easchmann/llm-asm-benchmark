# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# For each query t in [0, q):
#   idx[t] = smallest i in [0, n] such that (i == n) or (sorted[i] >= keys[t])
#
# Binary search per query: maintain the invariant that the answer lies in
# [lo, hi], starting with lo = 0 and hi = n.
#   while lo < hi:
#       mid = lo + (hi - lo) / 2
#       if sorted[mid] < key: lo = mid + 1  (answer must be after mid)
#       else:                 hi = mid      (mid itself is a valid candidate)
# When lo == hi, that is the answer.
#
# Register usage (System V arguments: rdi=n, rsi=sorted, rdx=q, rcx=keys, r8=idx)
#   rax : lo (and final answer)
#   r10 : hi
#   r11 : mid (scratch)
#   r9  : current query key
#   rdi : remaining query count
#   rcx : pointer to next key
#   r8  : pointer to next output slot

	.text
	.globl lower_bound
	.type  lower_bound, @function
lower_bound:
	# rdx = q >= 1 per contract, but handle q <= 0 defensively.
	test	%rdx, %rdx
	jle	.Ldone

.Lquery_loop:
	mov	(%rcx), %r9		# key = keys[t]
	xor	%eax, %eax		# lo = 0
	mov	%rdi, %r10		# hi = n

.Lsearch:
	cmp	%r10, %rax		# if lo == hi, we are done
	je	.Lstore

	mov	%r10, %r11
	sub	%rax, %r11
	shr	$1, %r11
	add	%rax, %r11		# mid = lo + (hi - lo) / 2

	cmp	(%rsi,%r11,8), %r9	# compare key with sorted[mid]
	jge	.Lupper			# sorted[mid] >= key -> hi = mid

	lea	1(%r11), %rax		# sorted[mid] < key -> lo = mid + 1
	jmp	.Lsearch

.Lupper:
	mov	%r11, %r10
	jmp	.Lsearch

.Lstore:
	mov	%rax, (%r8)		# idx[t] = lo

	add	$8, %rcx		# advance keys pointer
	add	$8, %r8			# advance idx pointer
	dec	%rdx
	jne	.Lquery_loop

.Ldone:
	ret

	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
