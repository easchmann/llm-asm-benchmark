# prefix_sum.S
#
# void prefix_sum(long n, const long *a, long *out)
#
# n  -> rdi
# a  -> rsi
# out-> rdx
#
# Computes an inclusive 64-bit prefix sum: out[i] = sum_{k=0..i} a[k].
# Two's complement wrapping addition is used for overflow, matching C's
# signed-integer wrap on x86-64.

	.text
	.globl	prefix_sum
	.type	prefix_sum, @function
prefix_sum:
	xorl	%eax, %eax		# rax = running sum = 0
	xorl	%ecx, %ecx		# rcx = i = 0

.Lloop:
	cmpq	%rdi, %rcx		# while (i < n)
	jge	.Ldone

	addq	(%rsi,%rcx,8), %rax	# rax += a[i]
	movq	%rax, (%rdx,%rcx,8)	# out[i] = rax

	incq	%rcx			# i++
	jmp	.Lloop

.Ldone:
	ret
	.size	prefix_sum, .-prefix_sum

	.section .note.GNU-stack,"",@progbits
