/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 *   rdi = n          (long, n >= 1)
 *   rsi = q          (const double *)
 *   xmm0 = tiny      (double)
 *   rdx = shock      (long *)
 *
 * Cell k of the state (-1 <= k <= n) lives at q[7*(k+1) .. 7*(k+1)+6]:
 *   v=0 density, v=1 x-velocity, v=4 pressure, v=5 gamma.
 * For output cell i (0 <= i < n) the base of cell i-1 is q + 56*i.
 * Offsets relative to that base:
 *   cell i-1: rho 0,   u 8,   p 32,  gamma 40
 *   cell i  : rho 56,  u 64,  p 88,  gamma 96
 *   cell i+1: rho 112, u 120, p 144, gamma 152
 *
 * Condition 1: 0.5*|p_{i+1}-p_{i-1}| >= 0.5*min(p_{i-1},p_i,p_{i+1})
 * Condition 2: 0.5*(u_{i+1}-u_{i-1}) <= -0.1*min(c_{i-1},c_i,c_{i+1})
 *   with c = sqrt(gamma*p / max(rho,tiny))
 * shock[i] = cond1 && cond2
 */

	.text
	.p2align	4
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
spark_shockdetect:
	movq	%rdi, %rcx		# loop counter = n
	movsd	.Lhalf(%rip), %xmm14	# 0.5
	movsd	.Lm01(%rip), %xmm15	# -0.1
	movsd	.Labsmsk(%rip), %xmm13	# 0x7fffffffffffffff (fabs mask)

.Lloop:
	/* ---- pressures ---- */
	movsd	32(%rsi), %xmm1		# p_{i-1}
	movsd	88(%rsi), %xmm2		# p_{i}
	movsd	144(%rsi), %xmm3	# p_{i+1}

	movapd	%xmm1, %xmm4
	minsd	%xmm2, %xmm4
	minsd	%xmm3, %xmm4		# pmin
	mulsd	%xmm14, %xmm4		# rhs1 = 0.5*pmin

	movapd	%xmm3, %xmm5
	subsd	%xmm1, %xmm5		# p_{i+1} - p_{i-1}
	andpd	%xmm13, %xmm5		# |p_{i+1} - p_{i-1}|
	mulsd	%xmm14, %xmm5		# lhs1 = 0.5*|dp|

	ucomisd	%xmm4, %xmm5		# lhs1 >= rhs1 ?
	setae	%r8b			# condition 1

	/* ---- sound speed of cell i-1 ---- */
	movsd	0(%rsi), %xmm6		# rho_{i-1}
	maxsd	%xmm0, %xmm6		# max(rho, tiny)
	movsd	40(%rsi), %xmm7		# gamma_{i-1}
	mulsd	%xmm1, %xmm7		# gamma*p
	divsd	%xmm6, %xmm7
	sqrtsd	%xmm7, %xmm7		# c_{i-1}

	/* ---- sound speed of cell i ---- */
	movsd	56(%rsi), %xmm6		# rho_{i}
	maxsd	%xmm0, %xmm6
	movsd	96(%rsi), %xmm8		# gamma_{i}
	mulsd	%xmm2, %xmm8
	divsd	%xmm6, %xmm8
	sqrtsd	%xmm8, %xmm8		# c_{i}
	minsd	%xmm8, %xmm7

	/* ---- sound speed of cell i+1 ---- */
	movsd	112(%rsi), %xmm6	# rho_{i+1}
	maxsd	%xmm0, %xmm6
	movsd	152(%rsi), %xmm8	# gamma_{i+1}
	mulsd	%xmm3, %xmm8
	divsd	%xmm6, %xmm8
	sqrtsd	%xmm8, %xmm8		# c_{i+1}
	minsd	%xmm8, %xmm7		# cmin

	mulsd	%xmm15, %xmm7		# rhs2 = -0.1*cmin

	/* ---- x-velocity difference ---- */
	movsd	8(%rsi), %xmm9		# u_{i-1}
	movsd	120(%rsi), %xmm10	# u_{i+1}
	subsd	%xmm9, %xmm10		# u_{i+1} - u_{i-1}
	mulsd	%xmm14, %xmm10		# lhs2 = 0.5*du

	ucomisd	%xmm7, %xmm10		# lhs2 <= rhs2 ?
	setbe	%r9b			# condition 2

	/* ---- combine and store ---- */
	andb	%r9b, %r8b
	movzbl	%r8b, %eax
	movq	%rax, (%rdx)		# shock[i] = 0 or 1

	addq	$56, %rsi		# advance one cell (7 doubles)
	addq	$8, %rdx
	decq	%rcx
	jnz	.Lloop
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata
	.p2align	3
.Lhalf:
	.double	0.5
	.p2align	3
.Lm01:
	.double	-0.1
	.p2align	3
.Labsmsk:
	.quad	0x7fffffffffffffff

	.section	.note.GNU-stack,"",@progbits
