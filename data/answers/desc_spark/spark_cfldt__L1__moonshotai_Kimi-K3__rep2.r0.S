	.text
	.p2align 4
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
	movq	%rsi, %rdx			# current cell pointer
	imul	$56, %rdi, %rax			# n * 7 * 8 bytes
	leaq	(%rsi,%rax), %rsi		# end pointer (n >= 1)

	xorpd	%xmm3, %xmm3			# maxrate = 0.0

	movabs	$0x3ff0000000000000, %rax
	movq	%rax, %xmm2
	divsd	%xmm0, %xmm2			# xmm2 = 1.0 / dx

	movabs	$0x7fffffffffffffff, %rax
	movq	%rax, %xmm5			# mask for |x|

.Lloop:
	movsd	8(%rdx), %xmm4			# u = x-velocity
	andpd	%xmm5, %xmm4			# xmm4 = |u|

	movsd	40(%rdx), %xmm6			# gamma
	mulsd	32(%rdx), %xmm6			# gamma * p
	divsd	(%rdx), %xmm6			# gamma * p / rho
	sqrtsd	%xmm6, %xmm6			# sound speed

	addsd	%xmm4, %xmm6			# |u| + c_s
	mulsd	%xmm2, %xmm6			# rate = (...) / dx
	maxsd	%xmm6, %xmm3			# maxrate = max(maxrate, rate)

	addq	$56, %rdx
	cmpq	%rdx, %rsi
	jne	.Lloop

	xorpd	%xmm4, %xmm4
	ucomisd	%xmm4, %xmm3			# maxrate == 0.0 ?
	je	.Lzero

	movapd	%xmm1, %xmm0
	divsd	%xmm3, %xmm0			# return cfl / maxrate
	ret

.Lzero:
	movabs	$0x7fefffffffffffff, %rax	# DBL_MAX
	movq	%rax, %xmm0
	ret
	.size	spark_cfldt, .-spark_cfldt
	.section .note.GNU-stack,"",@progbits
