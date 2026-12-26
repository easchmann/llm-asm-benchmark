	.section	.rodata
	.p2align	4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lone:
	.double	1.0
.Ldbl_max:
	.quad	0x7fefffffffffffff

	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	# xmm2 = 1 / dx
	movsd	.Lone(%rip), %xmm2
	divsd	%xmm0, %xmm2

	# xmm6 = largest rate seen so far
	xorpd	%xmm6, %xmm6

	.p2align	4
.Lloop:
	# Sound speed: sqrt(gamma * pressure / density)
	movsd	32(%rsi), %xmm3
	mulsd	40(%rsi), %xmm3
	divsd	(%rsi), %xmm3
	sqrtsd	%xmm3, %xmm3

	# rate = (abs(x_velocity) + sound_speed) * (1 / dx)
	movsd	8(%rsi), %xmm4
	andpd	.Labs_mask(%rip), %xmm4
	addsd	%xmm4, %xmm3
	mulsd	%xmm2, %xmm3
	maxsd	%xmm3, %xmm6

	addq	$56, %rsi
	decq	%rdi
	jnz	.Lloop

	# A zero maximum rate means an effectively unlimited timestep.
	xorpd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm6
	je	.Lzero_rate

	movsd	%xmm1, %xmm0
	divsd	%xmm6, %xmm0
	ret

.Lzero_rate:
	movsd	.Ldbl_max(%rip), %xmm0
	ret
	.size	spark_cfldt, .-spark_cfldt

	.section	.note.GNU-stack,"",@progbits
