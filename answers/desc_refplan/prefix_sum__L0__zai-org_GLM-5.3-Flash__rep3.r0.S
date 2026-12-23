# void prefix_sum(long n, const long *a, long *out)
# Computes the inclusive prefix sum: out[i] = a[0] + a[1] + ... + a[i].
# GNU assembler, AT&T syntax, x86-64 System V.

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%eax, %eax		# rax = running sum s = 0
	xorl	%ecx, %ecx		# rcx = index i = 0
	jmp	.Lcheck

.Lloop:
	addq	(%rsi,%rcx,8), %rax	# s += a[i]
	movq	%rax, (%rdx,%rcx,8)	# out[i] = s
	incq	%rcx

.Lcheck:
	cmpq	%rdi, %rcx
	jl	.Lloop

	retq
	.size	prefix_sum, .-prefix_sum
