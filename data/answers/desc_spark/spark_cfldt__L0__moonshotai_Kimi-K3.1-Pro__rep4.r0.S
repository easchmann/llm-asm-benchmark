	.section .rodata
	.p2align 4
.Labs_mask:
	.quad	0x7fffffffffffffff
	.quad	0
.Lone:
	.double	1.0
.Ldbl_max:
	.quad	0x7fefffffffffffff

	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	# xmm2 = inv = 1.0 / dx
	movsd	.Lone(%rip), %xmm2
	divsd	%xmm0, %xmm2

	# xmm3 = maxrate = 0.0; xmm1 remains cfl
	xorpd	%xmm3, %xmm3

.Lloop:
	# xmm4 = abs(c[VELX])
	movsd	8(%rsi), %xmm4
	andpd	.Labs_mask(%rip), %xmm4

	# xmm5 = sqrt(c[GAMC] * c[PRES] / c[DENS])
	movsd	40(%rsi), %xmm5
	mulsd	32(%rsi), %xmm5
	divsd	(%rsi), %xmm5
	sqrtsd	%xmm5, %xmm5

	# xmm5 = rate = (u + sound_speed) * inv
	addsd	%xmm4, %xmm5
	mulsd	%xmm2, %xmm5

	# Compare rate * cfl with maxrate * cfl, preserving the
	# operation ordering and comparison semantics of the source.
	movapd	%xmm5, %xmm6
	mulsd	%xmm1, %xmm6
	movapd	%xmm3, %xmm7
	mulsd	%xmm1, %xmm7
	ucomisd	%xmm7, %xmm6
	ja	.Lupdate_max

.Lnext:
	addq	$56, %rsi
	decq	%rdi
	jne	.Lloop

	# return maxrate != 0.0 ? cfl / maxrate : DBL_MAX
	xorpd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm3
	je	.Lzero_rate
	movapd	%xmm1, %xmm0
	divsd	%xmm3, %xmm0
	ret

.Lupdate_max:
	movapd	%xmm5, %xmm3
	jmp	.Lnext

.Lzero_rate:
	movsd	.Ldbl_max(%rip), %xmm0
	ret
	.size	spark_cfldt, .-spark_cfldt

	.section .note.GNU-stack,"",@progbits
