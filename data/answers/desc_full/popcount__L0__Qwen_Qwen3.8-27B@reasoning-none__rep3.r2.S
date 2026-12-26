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
	movq	%rsi, %r13		# r13 = a
	movq	%rdx, %r14		# r14 = counts

.Lstart:
	cmpq	%r12, %rdi
	je	.Ldone

	# v = a[i]
	movq	(%r13,%r12,8), %r15	# r15 = v = a[i]

	# Count bits using the algorithm: c = 0; while (v) { v &= v-1; c++; }
	movq	$0, %rax		# rax = c

.Linner:
	testq	%r15, %r15
	je	.Lstore
	# v &= v - 1
	movq	%r15, %rcx
	decq	%rcx
	andq	%rcx, %r15
	incq	%rax
	jmp	.Linner

.Lstore:
	# counts[i] = c
	movq	%rax, (%r14,%r12,8)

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
