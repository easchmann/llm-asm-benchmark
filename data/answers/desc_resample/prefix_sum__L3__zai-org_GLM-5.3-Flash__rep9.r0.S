# prefix_sum(long n, const long *a, long *out)
# Computes out[i] = a[0] + a[1] + ... + a[i] for i in [0, n).
#
# System V AMD64 calling convention:
#   rdi = n       (>= 1)
#   rsi = a       (n elements, 8 bytes each, does not overlap out)
#   rdx = out     (n elements, output only)
#
# The prefix sum has a serial dependency chain, so a simple scalar
# loop is used: out[0] = a[0], then out[i] = out[i-1] + a[i].

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	# n >= 1 is guaranteed, so out[0] = a[0] always happens.
	xorl	%ecx, %ecx		# i = 0
	movq	(%rsi,%rcx,8), %rax	# rax = a[0]
	movq	%rax, (%rdx,%rcx,8)	# out[0] = a[0]

	# We still need to write elements 1 .. n-1.
	decq	%rdi			# rdi = n - 1 (number of remaining elements)
	jz	.Ldone			# n == 1: nothing more to do

.Lloop:
	# rax = running prefix sum, rcx = i (current element just written)
	incq	%rcx			# i++
	addq	(%rsi,%rcx,8), %rax	# rax += a[i]
	movq	%rax, (%rdx,%rcx,8)	# out[i] = rax
	cmpq	%rdi, %rcx
	jl	.Lloop			# while (i < n - 1)

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum
