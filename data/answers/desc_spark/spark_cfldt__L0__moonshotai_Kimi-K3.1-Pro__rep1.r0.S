	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	# xmm0 = dx, xmm1 = cfl, rdi = n, rsi = q
	movsd	.Lone(%rip), %xmm2
	divsd	%xmm0, %xmm2		# xmm2 = inv = 1.0 / dx
	xorpd	%xmm3, %xmm3		# xmm3 = maxrate = 0.0

	testq	%rdi, %rdi
	jle	.Lreturn_dbl_max

	.p2align 4
.Lloop:
	# u = abs(c[VELX]); clearing the sign bit is equivalent for
	# all non-NaN inputs, and NaNs cannot cause a maxrate update.
	movsd	8(%rsi), %xmm4
	andpd	.Labs_mask(%rip), %xmm4

	# rate = (u + sqrt(c[GAMC] * c[PRES] / c[DENS])) * inv
	movsd	40(%rsi), %xmm5
	mulsd	32(%rsi), %xmm5
	divsd	(%rsi), %xmm5
	sqrtsd	%xmm5, %xmm5
	addsd	%xmm4, %xmm5
	mulsd	%xmm2, %xmm5

	# Compare rate * cfl with maxrate * cfl, preserving the
	# source expression's rounding and overflow behavior.
	movapd	%xmm5, %xmm6
	mulsd	%xmm1, %xmm6
	movapd	%xmm3, %xmm7
	mulsd	%xmm1, %xmm7
	ucomisd	%xmm7, %xmm6
	jbe	.Lno_update		# also handles an unordered comparison
	movapd	%xmm5, %xmm3

.Lno_update:
	addq	$56, %rsi		# advance by seven doubles
	decq	%rdi
	jne	.Lloop

	# return maxrate != 0.0 ? cfl / maxrate : DBL_MAX
	xorpd	%xmm4, %xmm4
	ucomisd	%xmm4, %xmm3
	je	.Lreturn_dbl_max
	movapd	%xmm1, %xmm0
	divsd	%xmm3, %xmm0
	ret

.Lreturn_dbl_max:
	movsd	.Ldbl_max(%rip), %xmm0
	ret
	.size	spark_cfldt, .-spark_cfldt

	.section	.rodata
	.p2align 3
.Lone:
	.quad	0x3ff0000000000000	# 1.0

	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff

	.p2align 3
.Ldbl_max:
	.quad	0x7fefffffffffffff	# DBL_MAX

	.section	.note.GNU-stack,"",@progbits
