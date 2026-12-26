	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	# xmm0 = dx, xmm1 = cfl
	movsd	.LC_one(%rip), %xmm2
	divsd	%xmm0, %xmm2		# xmm2 = inv = 1.0 / dx
	pxor	%xmm3, %xmm3		# xmm3 = maxrate = 0.0

.Lloop:
	movsd	8(%rsi), %xmm4		# x-velocity
	psllq	$1, %xmm4
	psrlq	$1, %xmm4		# xmm4 = abs(velocity)

	movsd	40(%rsi), %xmm5		# gamma
	mulsd	32(%rsi), %xmm5		# gamma * pressure
	divsd	0(%rsi), %xmm5		# ... / density
	sqrtsd	%xmm5, %xmm5

	addsd	%xmm5, %xmm4
	mulsd	%xmm2, %xmm4		# xmm4 = rate

	movapd	%xmm4, %xmm5
	mulsd	%xmm1, %xmm5		# rate * cfl
	movapd	%xmm3, %xmm6
	mulsd	%xmm1, %xmm6		# maxrate * cfl

	comisd	%xmm6, %xmm5
	jbe	.Lnext			# also handles an unordered comparison
	movapd	%xmm4, %xmm3		# maxrate = rate

.Lnext:
	addq	$56, %rsi		# advance by seven doubles
	decq	%rdi
	jne	.Lloop

	pxor	%xmm4, %xmm4
	ucomisd	%xmm4, %xmm3		# compare maxrate with 0.0
	jp	.Ldivide			# NaN != 0.0
	jne	.Ldivide

	movsd	.LC_dbl_max(%rip), %xmm0
	ret

.Ldivide:
	movapd	%xmm1, %xmm0
	divsd	%xmm3, %xmm0		# cfl / maxrate
	ret

	.size	spark_cfldt, .-spark_cfldt

	.section	.rodata
	.align	8
.LC_one:
	.double	1.0
.LC_dbl_max:
	.quad	0x7fefffffffffffff

	.section	.note.GNU-stack,"",@progbits
