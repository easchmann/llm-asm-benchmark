	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	/* xmm2 = lambda = 1 / dx */
	movabsq	$0x3ff0000000000000, %rax
	movq	%rax, %xmm2
	divsd	%xmm0, %xmm2

	/* xmm3 = R*, initially zero; xmm4 = cfl * R* */
	xorpd	%xmm3, %xmm3
	movapd	%xmm1, %xmm4
	mulsd	%xmm3, %xmm4

	/* xmm7 = mask for clearing the sign bit of a double */
	movabsq	$0x7fffffffffffffff, %rax
	movq	%rax, %xmm7

.Lcell_loop:
	/* xmm5 = sqrt((gamma * pressure) / density) */
	movsd	32(%rsi), %xmm5
	mulsd	40(%rsi), %xmm5
	divsd	(%rsi), %xmm5
	sqrtsd	%xmm5, %xmm5

	/* xmm6 = R_i = (abs(u) + sqrt(a^2)) * lambda */
	movsd	8(%rsi), %xmm6
	andpd	%xmm7, %xmm6
	addsd	%xmm5, %xmm6
	mulsd	%xmm2, %xmm6

	/* Compare cfl * R_i with cfl * R*, in cell order. */
	movapd	%xmm6, %xmm5
	mulsd	%xmm1, %xmm5
	ucomisd	%xmm4, %xmm5
	jbe	.Lno_update

	movapd	%xmm6, %xmm3
	movapd	%xmm5, %xmm4

.Lno_update:
	addq	$56, %rsi
	decq	%rdi
	jne	.Lcell_loop

	/* Return cfl / R*, or DBL_MAX when R* is zero. */
	xorpd	%xmm5, %xmm5
	ucomisd	%xmm5, %xmm3
	je	.Lzero_result

	movapd	%xmm1, %xmm0
	divsd	%xmm3, %xmm0
	ret

.Lzero_result:
	movabsq	$0x7fefffffffffffff, %rax
	movq	%rax, %xmm0
	ret

	.size	spark_cfldt, .-spark_cfldt
	.section	.note.GNU-stack,"",@progbits
