# prefix_sum(long n, const long *a, long *out)
#
# System V AMD64:  n = %rdi, a = %rsi, out = %rdx
#
# out[i] = sum_{j=0..i} a[j]   for 0 <= i < n
#
# The recurrence is inherently serial: out[i] depends on out[i-1], so a
# simple scalar loop is used (no vector code can remove that dependency
# without a more complex logarithmic shift/add scheme, which is not
# needed here).  Arithmetic is 64-bit two's complement and wraps on
# overflow, exactly like C's signed long addition on x86-64.

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%eax, %eax		# rax = running sum = 0
	testq	%rdi, %rdi		# n >= 1, but stay safe for n <= 0
	jle	.Ldone

	xorl	%ecx, %ecx		# rcx = i = 0
.Lloop:
	addq	(%rsi,%rcx,8), %rax	# rax += a[i]
	movq	%rax, (%rdx,%rcx,8)	# out[i] = rax
	incq	%rcx			# i++
	cmpq	%rdi, %rcx		# compare i with n
	jl	.Lloop			# loop while i < n

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
