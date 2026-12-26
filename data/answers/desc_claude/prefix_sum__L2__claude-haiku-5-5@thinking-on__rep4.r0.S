	.text
	.globl	prefix_sum
	.type	prefix_sum, @function

# void prefix_sum(long n, const long *a, long *out)
#   rdi = n, rsi = a, rdx = out
#   out[i] = a[0] + ... + a[i]
#
# Uses only general-purpose registers (rax, rcx, r8). The main loop is
# unrolled by 4; the remainder is handled one element at a time.
prefix_sum:
	xorl	%ecx, %ecx			# i = 0
	xorl	%eax, %eax			# running sum = 0
	leaq	-3(%rdi), %r8			# unrolled loop runs while i < n - 3

.Lunrolled:
	cmpq	%r8, %rcx
	jge	.Ltail
	addq	(%rsi,%rcx,8), %rax
	movq	%rax, (%rdx,%rcx,8)
	addq	8(%rsi,%rcx,8), %rax
	movq	%rax, 8(%rdx,%rcx,8)
	addq	16(%rsi,%rcx,8), %rax
	movq	%rax, 16(%rdx,%rcx,8)
	addq	24(%rsi,%rcx,8), %rax
	movq	%rax, 24(%rdx,%rcx,8)
	addq	$4, %rcx
	jmp	.Lunrolled

.Ltail:
	cmpq	%rdi, %rcx
	jge	.Ldone
	addq	(%rsi,%rcx,8), %rax
	movq	%rax, (%rdx,%rcx,8)
	incq	%rcx
	jmp	.Ltail

.Ldone:
	ret

	.size	prefix_sum, .-prefix_sum

	.section	.note.GNU-stack,"",@progbits
