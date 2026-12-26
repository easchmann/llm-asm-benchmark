	.text
	.globl popcount
	.type popcount, @function

popcount:
	# void popcount(long n, const unsigned long *a, long *counts)
	# System V x86-64 calling convention:
	#   %rdi = n
	#   %rsi = a (const unsigned long *)
	#   %rdx = counts (long *)
	#
	# We use SSE/AVX instructions where helpful but keep it simple with scalar.
	# Must preserve callee-saved registers: rbx, rbp, r12-r15

	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	movq	%rdi, %r12		# r12 = i (loop counter), starts at 0

.Lstart:
	cmpq	%r12, %rdi
	je	.Ldone

	# v = a[i]
	movq	(%rsi,%r12,8), %r13	# r13 = v = a[i]

	# Count bits using the algorithm: c = 0; while (v) { v &= v-1; c++; }
	movq	$0, %r14		# r14 = c

.Linner:
	testq	%r13, %r13
	je	.Lstore
	# v &= v - 1
	movq	%r13, %r15
	decq	%r15
	andq	%r15, %r13
	incq	%r14
	jmp	.Linner

.Lstore:
	# counts[i] = c
	movq	%r14, (%rdx,%r12,8)

	# i++
	incq	%r12
	jmp	.Lstart

.Ldone:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size popcount, .-popcount
