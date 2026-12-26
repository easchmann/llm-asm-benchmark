	.section	.rodata
	.p2align	4
.L_abs_mask:
	.quad	0x7fffffffffffffff
	.quad	0x0000000000000000
.L_one:
	.double	1.0
.L_dbl_max:
	.quad	0x7fefffffffffffff

	.text
	.p2align	4
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	.cfi_startproc
	# xmm0 = dx, xmm1 = cfl
	# rdi = n, rsi = q

	movsd	.L_one(%rip), %xmm2
	divsd	%xmm0, %xmm2		# xmm2 = 1 / dx
	xorpd	%xmm3, %xmm3		# xmm3 = maxrate = 0

.L_cell_loop:
	movsd	0(%rsi), %xmm4		# density
	movsd	8(%rsi), %xmm5		# x-velocity
	andpd	.L_abs_mask(%rip), %xmm5	# |u|

	movsd	32(%rsi), %xmm6		# pressure
	mulsd	40(%rsi), %xmm6		# gamma * p
	divsd	%xmm4, %xmm6		# gamma * p / rho
	sqrtsd	%xmm6, %xmm6
	addsd	%xmm5, %xmm6		# |u| + sound speed
	mulsd	%xmm2, %xmm6		# rate

	# Update maxrate only when rate > maxrate.  This also leaves
	# maxrate unchanged if the comparison is unordered.
	comisd	%xmm3, %xmm6
	jbe	.L_no_update
	movsd	%xmm6, %xmm3
.L_no_update:
	addq	$56, %rsi		# seven doubles per cell
	decq	%rdi
	jne	.L_cell_loop

	xorpd	%xmm4, %xmm4
	ucomisd	%xmm4, %xmm3
	je	.L_zero_maxrate

	movsd	%xmm1, %xmm0
	divsd	%xmm3, %xmm0		# cfl / maxrate
	ret

.L_zero_maxrate:
	movsd	.L_dbl_max(%rip), %xmm0
	ret
	.cfi_endproc
	.size	spark_cfldt, .-spark_cfldt

	.section	.note.GNU-stack,"",@progbits
