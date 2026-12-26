	.text
	.globl	nrm2
	.type	nrm2, @function

# double nrm2(long n, const double *x)
#   rdi = n (number of elements, n >= 1)
#   rsi = x (pointer to array of doubles)
#   returns sqrt(sum_i x[i]^2) in %xmm0

nrm2:
	xorpd	%xmm0, %xmm0		# sum = 0.0
	testq	%rdi, %rdi
	jle	.done			# nothing to do if n <= 0

	.p2align	4
.Lloop:
	movsd	(%rsi), %xmm1		# load x[i]
	mulsd	%xmm1, %xmm1		# x[i] * x[i]
	addsd	%xmm1, %xmm0		# sum += x[i]^2
	addq	$8, %rsi		# advance pointer
	decq	%rdi
	jnz	.Lloop

.done:
	sqrtsd	%xmm0, %xmm0		# sqrt(sum)
	ret

	.size	nrm2, .-nrm2

	.section .note.GNU-stack,"",@progbits
