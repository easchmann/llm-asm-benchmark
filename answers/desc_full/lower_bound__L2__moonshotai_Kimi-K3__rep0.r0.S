	.text
	.globl	lower_bound
	.type	lower_bound, @function
# void lower_bound(long n, const long *sorted, long q,
#                  const long *keys, long *idx)
# rdi = n, rsi = sorted, rdx = q, rcx = keys, r8 = idx
lower_bound:
	movq	%rcx, %r9		# r9 = current key pointer
	leaq	(%rcx,%rdx,8), %rcx	# rcx = one past last key
.Louter:
	movq	(%r9), %rdx		# rdx = key = keys[t]
	xorl	%eax, %eax		# lo = 0
	movq	%rdi, %r11		# hi = n
.Linner:
	leaq	(%rax,%r11), %r10
	shrq	$1, %r10		# mid = (lo + hi) / 2
	cmpq	%rdx, (%rsi,%r10,8)	# sorted[mid] - key
	jge	.Lset_hi		# sorted[mid] >= key
	leaq	1(%r10), %rax		# lo = mid + 1
	jmp	.Lcheck
.Lset_hi:
	movq	%r10, %r11		# hi = mid
.Lcheck:
	cmpq	%r11, %rax		# lo < hi ?
	jb	.Linner
	movq	%rax, (%r8)		# idx[t] = lo
	addq	$8, %r9
	addq	$8, %r8
	cmpq	%rcx, %r9		# more keys ?
	jb	.Louter
	ret
	.size	lower_bound, .-lower_bound
	.section	.note.GNU-stack,"",@progbits
