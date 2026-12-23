/* spark_cfldt: compute the CFL-limited timestep.
 *
 *   double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 * Per cell i (stride 7 doubles):
 *   rho   = q[7*i+0], u = q[7*i+1], p = q[7*i+4], gamma = q[7*i+5]
 *   rate  = (|u| + sqrt(gamma*p/rho)) * (1/dx)
 *   maxrate = max over all rates
 * Returns cfl/maxrate, or DBL_MAX if maxrate == 0.
 */
	.text
	.p2align 4
	.globl	spark_cfldt
	.type	spark_cfldt, @function
spark_cfldt:
	xorpd	%xmm2, %xmm2		# maxrate = 0.0
	movsd	.Lone(%rip), %xmm5
	divsd	%xmm0, %xmm5		# xmm5 = 1/dx

	.p2align 4
.Lcfldt_loop:
	movsd	8(%rsi), %xmm3		# xmm3 = u
	andpd	.Labsmask(%rip), %xmm3	# xmm3 = |u|
	movsd	40(%rsi), %xmm4		# xmm4 = gamma
	mulsd	32(%rsi), %xmm4		# xmm4 = gamma * p
	divsd	(%rsi), %xmm4		# xmm4 = gamma * p / rho
	sqrtsd	%xmm4, %xmm4		# xmm4 = sound speed
	addsd	%xmm4, %xmm3		# xmm3 = |u| + cs
	mulsd	%xmm5, %xmm3		# xmm3 = rate = (|u| + cs) * (1/dx)
	maxsd	%xmm3, %xmm2		# maxrate = max(maxrate, rate)
	addq	$56, %rsi		# next cell (7 doubles)
	decq	%rdi
	jnz	.Lcfldt_loop

	xorpd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm2		# maxrate == 0?
	je	.Lcfldt_max
	movsd	%xmm1, %xmm0		# xmm0 = cfl
	divsd	%xmm2, %xmm0		# xmm0 = cfl / maxrate
	ret

.Lcfldt_max:
	movabsq	$0x7FEFFFFFFFFFFFFF, %rax	# DBL_MAX
	movq	%rax, %xmm0
	ret
	.size	spark_cfldt, .-spark_cfldt

	.section	.rodata
	.p2align 4
.Labsmask:
	.quad	0x7FFFFFFFFFFFFFFF	# clears the sign bit
	.quad	0
	.p2align 3
.Lone:
	.quad	0x3FF0000000000000	# 1.0

	.section	.note.GNU-stack,"",@progbits
