	.section	.rodata
	.p2align	3
.Lone:
	.quad	0x3ff0000000000000	/* 1.0 */
.Ldbl_max:
	.quad	0x7fefffffffffffff	/* DBL_MAX */

	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	/* xmm2 = 1 / dx */
	movsd	.Lone(%rip), %xmm2
	divsd	%xmm0, %xmm2

	/* xmm3 = maxrate = 0 */
	xorpd	%xmm3, %xmm3

	/* xmm7 = mask for clearing a double's sign bit */
	movabsq	$0x7fffffffffffffff, %rax
	movq	%rax, %xmm7

	.p2align	4
.Lcell_loop:
	/* xmm5 = |u| */
	movsd	8(%rsi), %xmm5
	andpd	%xmm7, %xmm5

	/* xmm0 = sqrt(gamma * pressure / density) */
	movsd	40(%rsi), %xmm0
	mulsd	32(%rsi), %xmm0
	divsd	(%rsi), %xmm0
	sqrtsd	%xmm0, %xmm0

	/* xmm0 = rate = (|u| + sound_speed) * (1 / dx) */
	addsd	%xmm5, %xmm0
	mulsd	%xmm2, %xmm0

	/* Update maxrate only for an ordered rate greater than maxrate. */
	ucomisd	%xmm3, %xmm0
	jbe	.Lno_update
	movapd	%xmm0, %xmm3
.Lno_update:
	addq	$56, %rsi		/* seven doubles per cell */
	decq	%rdi
	jne	.Lcell_loop

	/* If maxrate == 0, return DBL_MAX. */
	xorpd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm3
	je	.Lzero_rate

	/* Otherwise return cfl / maxrate. */
	movapd	%xmm1, %xmm0
	divsd	%xmm3, %xmm0
	ret

.Lzero_rate:
	movsd	.Ldbl_max(%rip), %xmm0
	ret

	.size	spark_cfldt, .-spark_cfldt
	.section	.note.GNU-stack,"",@progbits
