	.text
	.p2align 4
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	# xmm3 = 1.0 / dx; cfl remains in xmm1.
	movsd	.LC_one(%rip), %xmm3
	divsd	%xmm0, %xmm3

	# Mask for clearing the sign bit of a double.
	movabsq	$0x7fffffffffffffff, %rax
	movq	%rax, %xmm5

	# xmm4 = largest rate encountered so far.
	xorpd	%xmm4, %xmm4

	.p2align 4
.Lcell_loop:
	# Absolute x-velocity.
	movsd	8(%rsi), %xmm2
	andpd	%xmm5, %xmm2

	# Sound speed: sqrt(gamma * pressure / density).
	movsd	40(%rsi), %xmm6
	mulsd	32(%rsi), %xmm6
	divsd	(%rsi), %xmm6
	sqrtsd	%xmm6, %xmm6

	# Cell rate and running maximum.
	addsd	%xmm6, %xmm2
	mulsd	%xmm3, %xmm2
	maxsd	%xmm2, %xmm4

	# Advance by one seven-double cell.
	addq	$56, %rsi
	decq	%rdi
	jne	.Lcell_loop

	# Return DBL_MAX when the largest rate is zero.
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm4
	je	.Lzero_rate

	movapd	%xmm1, %xmm0
	divsd	%xmm4, %xmm0
	ret

.Lzero_rate:
	movsd	.LC_dbl_max(%rip), %xmm0
	ret
	.size	spark_cfldt, .-spark_cfldt

	.section	.rodata
	.p2align 3
.LC_one:
	.quad	0x3ff0000000000000
.LC_dbl_max:
	.quad	0x7fefffffffffffff

	.section	.note.GNU-stack,"",@progbits
