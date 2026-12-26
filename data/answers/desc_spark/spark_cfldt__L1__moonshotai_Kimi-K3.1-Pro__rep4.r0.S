	.text
	.p2align	4
	.globl	spark_cfldt
	.type	spark_cfldt, @function

spark_cfldt:
	# xmm0 = dx, xmm1 = cfl
	movsd	.Lone(%rip), %xmm2
	divsd	%xmm0, %xmm2		# xmm2 = 1 / dx
	movapd	%xmm1, %xmm3		# preserve cfl
	xorpd	%xmm4, %xmm4		# maxrate = 0

.Lcell_loop:
	movsd	8(%rsi), %xmm5		# x-velocity
	andpd	.Labs_mask(%rip), %xmm5	# |u|

	movsd	40(%rsi), %xmm6		# gamma
	mulsd	32(%rsi), %xmm6		# gamma * pressure
	divsd	(%rsi), %xmm6		# gamma * pressure / density
	sqrtsd	%xmm6, %xmm6

	addsd	%xmm6, %xmm5
	mulsd	%xmm2, %xmm5		# rate

	comisd	%xmm4, %xmm5
	jbe	.Lnext_cell		# also handles an unordered rate
	movsd	%xmm5, %xmm4		# maxrate = rate

.Lnext_cell:
	addq	$56, %rsi		# seven doubles per cell
	decq	%rdi
	jnz	.Lcell_loop

	xorpd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm4
	jne	.Lnonzero_maxrate

	movsd	.Ldbl_max(%rip), %xmm0
	ret

.Lnonzero_maxrate:
	movapd	%xmm3, %xmm0
	divsd	%xmm4, %xmm0		# cfl / maxrate
	ret

	.size	spark_cfldt, .-spark_cfldt

	.section	.rodata
	.p2align	4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lone:
	.double	1.0
	.p2align	3
.Ldbl_max:
	.quad	0x7fefffffffffffff

	.section	.note.GNU-stack,"",@progbits
