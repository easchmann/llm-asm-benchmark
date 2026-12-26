# void prefix_sum(long n, const long *a, long *out)
# calc: s = 0; for i in [0, n): s += a[i]; out[i] = s;
# NOTE: variable-size obj, but AT&T
# NOTE: variable-size obj, but AT&T
# NOTE: variable-size obj, but AT&T
	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# n  : rdi
	# a  : rsi
	# out: rdx
	xorl	%r9d, %r9d		# r9 = 0 (running sum)	# NOTE: variable-size obj, but AT&T
	xorl	%r10d, %r10d		# r10 = 0 (index i)
	# loop while i < n
1:
	cmpq	%rdi, %r10
	jge	2f
	addq	(%rsi,%r10,8), %r9	# s += a[i]
	movq	%r9, (%rdx,%r10,8)	# out[i] = s
	incq	%r10
	jmp	1b
2:
	ret
	.size	prefix_sum, .-prefix_sum
# correct: n=1 handled by generic loop
