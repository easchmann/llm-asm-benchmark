	.text
	.globl	lower_bound
	.type	lower_bound, @function

# void lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
#
# Per query: binary search with lo/hi kept in rax/r9, using cmov so the
# update is branchless. Only the loop-exit test branches.
# Callee-saved rbx and r12 are preserved.

lower_bound:
	push	%rbx
	push	%r12

	test	%rdx, %rdx
	jle	3f

1:	# next query
	mov	(%rcx), %r12		# r12 = key
	xor	%eax, %eax		# lo = 0
	mov	%rdi, %r9		# hi = n

2:	# while (lo < hi)
	cmp	%r9, %rax		# flags from rax - r9
	jge	4f

	mov	%r9, %r10
	sub	%rax, %r10		# r10 = hi - lo  (>= 0)
	shr	$1, %r10		# (hi - lo) / 2
	add	%rax, %r10		# r10 = mid
	mov	(%rsi,%r10,8), %r11	# r11 = sorted[mid]
	lea	1(%r10), %rbx		# rbx = mid + 1

	cmp	%r12, %r11		# flags from r11 - r12 = sorted[mid] - key
	cmovl	%rbx, %rax		# if sorted[mid] <  key: lo = mid + 1
	cmovge	%r10, %r9		# else                  hi = mid
	jmp	2b

4:	# idx[t] = lo
	mov	%rax, (%r8)
	add	$8, %r8
	add	$8, %rcx
	dec	%rdx
	jnz	1b

3:	pop	%r12
	pop	%rbx
	ret

	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
