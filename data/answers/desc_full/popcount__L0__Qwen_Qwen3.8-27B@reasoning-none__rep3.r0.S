	.text
	.globl popcount
	.type popcount, @function

popcount:
	# void popcount(long n, const unsigned long *a, long *counts)
	# System V x86-64 calling convention:
	#   %rdi = n
	#   %rsi = a (const unsigned long *)
	#   %rdx = counts (long *)
	#   %r12 = i (loop counter)
	#   %r13 = a[i] value
	#   %r14 = counts[i] value
	#   %r15 = temp
	#
	# Loop over n elements, for each:
	#   read a[i] into v
	#   count bits using v &= v-1, c++
	#   store c to counts[i]

	movq	%rdi, %r12		# r12 = i (starts at 0)
	# a is in %rsi, counts is in %rdx

.Lstart:
	cmpq	%r12, %rdi
	je	.Ldone

	# v = a[i]
	movq	(%rsi,%r12,8), %r13	# r13 = v = a[i]

	# c = 0
	movq	$0, %r14

	# while (v) { v &= v - 1; c++; }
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
	ret

	.size popcount, .-popcount
