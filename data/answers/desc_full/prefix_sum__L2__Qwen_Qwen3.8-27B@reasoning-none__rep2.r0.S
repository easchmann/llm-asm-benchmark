	.text
	.globl prefix_sum
	.type prefix_sum, @function
prefix_sum:
	# void prefix_sum(long n, const long *a, long *out)
	# rdi = n
	# rsi = a
	# rdx = out
	# Return value: void

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# rdi = n
	# rsi = a
	# rdx = out

	# Handle n == 0 (though spec says n >= 1, let's be safe)
	cmpq	$0, %rdi
	je	.Ldone

	# We'll use a scalar approach for simplicity and correctness.
	# For each element: sum += a[i]; out[i] = sum;

	movq	%rsi, %r12		# r12 = a
	movq	%rdx, %r13		# r13 = out
	movq	%rdi, %r14		# r14 = n
	movq	$0, %rbx		# rbx = index i
	movq	$0, %r15		# r15 = running sum

.Lloop:
	# Load a[i]
	movq	(%r12, %rbx, 8), %rax
	# sum += a[i]
	addq	%rax, %r15
	# out[i] = sum
	movq	%r15, (%r13, %rbx, 8)
	# i++
	addq	$1, %rbx
	# compare
	cmpq	%r14, %rbx
	jne	.Lloop

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size prefix_sum, .-prefix_sum
