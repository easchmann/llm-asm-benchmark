	.text
	.globl prefix_sum
	.type prefix_sum, @function

prefix_sum:
	# Arguments (System V AMD64 ABI):
	#   rdi = n
	#   rsi = a
	#   rdx = out
	#
	# Compute prefix sum: s = 0; for i in 0..n-1: s += a[i]; out[i] = s;
	#
	# Callee-saved registers that must be preserved: rbx, r12-r15, rbp, rsp.

	pushq	%rbx
	pushq	%r12

	movq	%rsi, %rbx		# rbx = a
	movq	%rdx, %r12		# r12 = out
	movq	%rdi, %rcx		# rcx = n

	cmpq	$0, %rcx
	jle	.Ldone

	# Load first element and start with s = a[0]
	movq	(%rbx), %rax		# rax = s = a[0]
	movq	%rax, (%r12)		# out[0] = s
	movq	$1, %r8			# r8 = i = 1
	leaq	8(%rbx), %r9		# r9 = a + 8 (pointer to a[1])
	leaq	8(%r12), %r10	# r10 = out + 8 (pointer to out[1])

.Lloop:
	cmpq	%r8, %rcx
	je	.Ldone

	movq	(%r9), %r11		# r11 = a[i]
	addq	%r11, %rax		# s += a[i]
	movq	%rax, (%r10)		# out[i] = s

	addq	$8, %r9			# r9 += 8
	addq	$8, %r10		# r10 += 8
	incq	%r8			# i++
	jmp	.Lloop

.Ldone:
	popq	%r12
	popq	%rbx
	ret

	.size prefix_sum, .-prefix_sum
