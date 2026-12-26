	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	# rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl  ->  xmm0 = dt

	movsd	.Lone(%rip), %xmm6
	divsd	%xmm0, %xmm6		# xmm6 = 1/dx
	movapd	%xmm6, %xmm0		# xmm0 = 1/dx (dx no longer needed)
	xorpd	%xmm2, %xmm2		# max rate so far = 0.0
	movapd	.Labsmask(%rip), %xmm3	# sign-clearing mask

	testq	%rdi, %rdi
	jle	.Ldone			# n <= 0 (undefined input) -> zero rate -> DBL_MAX
	cmpq	$4, %rdi
	jb	.Ltail			# small n: scalar tail only

	.p2align 4
.Lloop4:
	# ---------------- cell 0 ----------------
	movsd	0(%rsi), %xmm4		# rho
	movsd	8(%rsi), %xmm5		# vx
	movsd	32(%rsi), %xmm6		# p
	movsd	40(%rsi), %xmm7		# gamma
	mulsd	%xmm7, %xmm6		# gamma * p
	divsd	%xmm4, %xmm6		# gamma * p / rho
	sqrtsd	%xmm6, %xmm6		# sound speed c
	andpd	%xmm3, %xmm5		# |vx|
	addsd	%xmm5, %xmm6		# |vx| + c
	mulsd	%xmm0, %xmm6		# rate = (...) * (1/dx)
	maxsd	%xmm6, %xmm2		# max = max(max, rate)

	# ---------------- cell 1 ----------------
	movsd	56(%rsi), %xmm4
	movsd	64(%rsi), %xmm5
	movsd	88(%rsi), %xmm6
	movsd	96(%rsi), %xmm7
	mulsd	%xmm7, %xmm6
	divsd	%xmm4, %xmm6
	sqrtsd	%xmm6, %xmm6
	andpd	%xmm3, %xmm5
	addsd	%xmm5, %xmm6
	mulsd	%xmm0, %xmm6
	maxsd	%xmm6, %xmm2

	# ---------------- cell 2 ----------------
	movsd	112(%rsi), %xmm4
	movsd	120(%rsi), %xmm5
	movsd	144(%rsi), %xmm6
	movsd	152(%rsi), %xmm7
	mulsd	%xmm7, %xmm6
	divsd	%xmm4, %xmm6
	sqrtsd	%xmm6, %xmm6
	andpd	%xmm3, %xmm5
	addsd	%xmm5, %xmm6
	mulsd	%xmm0, %xmm6
	maxsd	%xmm6, %xmm2

	# ---------------- cell 3 ----------------
	movsd	168(%rsi), %xmm4
	movsd	176(%rsi), %xmm5
	movsd	200(%rsi), %xmm6
	movsd	208(%rsi), %xmm7
	mulsd	%xmm7, %xmm6
	divsd	%xmm4, %xmm6
	sqrtsd	%xmm6, %xmm6
	andpd	%xmm3, %xmm5
	addsd	%xmm5, %xmm6
	mulsd	%xmm0, %xmm6
	maxsd	%xmm6, %xmm2

	addq	$224, %rsi		# advance 4 cells (4 * 56)
	subq	$4, %rdi
	cmpq	$4, %rdi
	jae	.Lloop4

	testq	%rdi, %rdi
	jz	.Ldone			# exact multiple of 4

	.p2align 4
.Ltail:
	movsd	0(%rsi), %xmm4		# rho
	movsd	8(%rsi), %xmm5		# vx
	movsd	32(%rsi), %xmm6		# p
	movsd	40(%rsi), %xmm7		# gamma
	mulsd	%xmm7, %xmm6		# gamma * p
	divsd	%xmm4, %xmm6		# gamma * p / rho
	sqrtsd	%xmm6, %xmm6		# c
	andpd	%xmm3, %xmm5		# |vx|
	addsd	%xmm5, %xmm6		# |vx| + c
	mulsd	%xmm0, %xmm6		# rate
	maxsd	%xmm6, %xmm2		# max
	addq	$56, %rsi
	decq	%rdi
	jnz	.Ltail

.Ldone:
	xorpd	%xmm5, %xmm5
	ucomisd	%xmm5, %xmm2		# compare max rate with 0.0
	jp	.Lnonzero		# unordered (NaN) -> divide anyway
	je	.Lmax			# max rate == 0 -> DBL_MAX
.Lnonzero:
	divsd	%xmm2, %xmm1		# cfl / max rate
	movapd	%xmm1, %xmm0
	ret
.Lmax:
	movsd	.Ldblmax(%rip), %xmm0
	ret

	.size	spark_cfldt, .-spark_cfldt

	.section	.rodata
	.align 16
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x0000000000000000
.Ldblmax:
	.quad	0x7fefffffffffffff	# DBL_MAX (bit-exact)
.Lone:
	.quad	0x3ff0000000000000	# 1.0

	.section	.note.GNU-stack,"",@progbits
