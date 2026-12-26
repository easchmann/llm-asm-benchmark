# void prefix_sum(long n, const long *a, long *out)
# System V AMD64: n = rdi, a = rsi, out = rdx
# Computes inclusive prefix sums: out[i] = sum_{j=0..i} a[j]

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%eax, %eax		# rax = running sum = 0
	xorl	%ecx, %ecx		# rcx = index i = 0
.PFX_loop:
	addq	(%rsi,%rcx,8), %rax	# rax += a[i]  (inclusive: includes a[i])
	movq	%rax, (%rdx,%rcx,8)	# out[i] = rax
	incq	%rcx			# i++
	cmpq	%rdi, %rcx		# i < n ?
	jb	.PFX_loop
	ret
	.size	prefix_sum, .-prefix_sum
