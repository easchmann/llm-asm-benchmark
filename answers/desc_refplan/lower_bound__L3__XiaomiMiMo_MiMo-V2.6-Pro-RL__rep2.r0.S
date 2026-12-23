# lower_bound(long n, const long *sorted, long q, const long *keys, long *idx)
#
# System V AMD64:  rdi = n,  rsi = sorted,  rdx = q,  rcx = keys,  r8 = idx
#
# For each key:  idx[i] = first j with sorted[j] >= key, or n if none exists.
# Uses a classic binary search with conditional moves (no branch inside the
# search loop except the loop test).  Only caller-saved registers are used
# apart from rbx, which is saved/restored.

	.text
	.globl	lower_bound
	.type	lower_bound, @function
	.p2align	4
lower_bound:
	pushq	%rbx			# keep n in rbx (needed for every key)
	movq	%rdi, %rbx		# rbx = n

	.p2align	4
.Lkey:
	movq	(%rcx), %r10		# r10 = key
	xorl	%r11d, %r11d		# lo = 0
	movq	%rbx, %rax		# hi = n
	jmp	.Lcheck

	.p2align	4
.Liter:
	leaq	(%r11, %rax), %r9	# lo + hi   (lo,hi <= n < 2^63, so no wrap)
	shrq	%r9			# mid = (lo + hi) >> 1  (logical, correct)
	leaq	1(%r9), %rdi		# mid + 1   (scratch; n lives in rbx)
	cmpq	%r10, (%rsi, %r9, 8)	# flags = sorted[mid] - key
	cmovl	%rdi, %r11		# sorted[mid] <  key -> lo = mid + 1
	cmovge	%r9, %rax		# sorted[mid] >= key -> hi = mid
.Lcheck:
	cmpq	%rax, %r11		# lo vs hi
	jb	.Liter			# while lo < hi  (lo <= hi always)

	movq	%r11, (%r8)		# idx[i] = answer = lo
	addq	$8, %rcx		# &keys[i+1]
	addq	$8, %r8			# &idx[i+1]
	decq	%rdx
	jnz	.Lkey

	popq	%rbx
	ret
	.size	lower_bound, .-lower_bound

	.section	.note.GNU-stack,"",@progbits
