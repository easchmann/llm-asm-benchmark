/* void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * SysV register use on entry:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Working registers:
 *   rsi = s0 cell pointer, r8 = s cell pointer, rcx = flux face pointer
 *   rdi = cells remaining
 *   xmm7 = r = dt/dx, xmm13 = 0.5
 *   xmm2..xmm6 = constants, xmm8..xmm12, xmm14, xmm15 = temporaries
 *   0..39(%rsp) = u[0..4] scratch
 */

	.macro COMP v
	# u0 = a[DENS] (or a[DENS]*a[v] for v != 0)
	movsd	0(%rsi), %xmm8
	# us = b[DENS] (or b[DENS]*b[v] for v != 0), b is the old state
	movsd	0(%r8), %xmm9
	.if \v
	mulsd	(8*\v)(%rsi), %xmm8
	mulsd	(8*\v)(%r8), %xmm9
	.endif
	# d = fr[v] - fl[v]
	movsd	(40+8*\v)(%rcx), %xmm10
	subsd	(8*\v)(%rcx), %xmm10
	# t = c3 * (r * d)   (equals c3 * -(r*d) with the sign applied by subtraction)
	mulsd	%xmm7, %xmm10
	mulsd	%xmm4, %xmm10
	# u = (c1*u0 + c2*us) - c3*(r*d)
	mulsd	%xmm2, %xmm8
	mulsd	%xmm3, %xmm9
	addsd	%xmm9, %xmm8
	subsd	%xmm10, %xmm8
	movsd	%xmm8, (8*\v)(%rsp)
	.endm

	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
spark_rkupdate:
	testq	%rdi, %rdi
	jle	.Lret

	subq	$64, %rsp

	movapd	%xmm0, %xmm7
	divsd	%xmm1, %xmm7			# r = dt / dx
	movsd	.Lhalf(%rip), %xmm13		# 0.5
	movq	%rdx, %r8			# b = s (cell pointer)

.Lcell:
	COMP	0
	COMP	1
	COMP	2
	COMP	3
	COMP	4

	# rho = u[0] > smalldens ? u[0] : smalldens
	movsd	(%rsp), %xmm8
	maxsd	%xmm5, %xmm8
	movsd	%xmm8, 0(%r8)			# b[DENS] = rho

	# vx, vy, vz, e
	movsd	8(%rsp), %xmm9
	divsd	%xmm8, %xmm9			# vx
	movsd	16(%rsp), %xmm10
	divsd	%xmm8, %xmm10			# vy
	movsd	24(%rsp), %xmm11
	divsd	%xmm8, %xmm11			# vz
	movsd	32(%rsp), %xmm12
	divsd	%xmm8, %xmm12			# e

	# e = smalle > e ? smalle : e
	movapd	%xmm6, %xmm14
	maxsd	%xmm12, %xmm14
	movapd	%xmm14, %xmm12

	movsd	%xmm9, 8(%r8)			# b[VELX]
	movsd	%xmm10, 16(%r8)			# b[VELY]
	movsd	%xmm11, 24(%r8)			# b[VELZ]
	movsd	%xmm12, 32(%r8)			# b[ENER]

	# ei = e - 0.5 * (vx*vx + vy*vy + vz*vz)
	movapd	%xmm9, %xmm14
	mulsd	%xmm9, %xmm14			# vx*vx
	movapd	%xmm10, %xmm15
	mulsd	%xmm10, %xmm15			# vy*vy
	addsd	%xmm15, %xmm14			# vx*vx + vy*vy
	movapd	%xmm11, %xmm15
	mulsd	%xmm11, %xmm15			# vz*vz
	addsd	%xmm15, %xmm14			# sum
	mulsd	%xmm13, %xmm14			# 0.5 * sum
	movapd	%xmm12, %xmm15
	subsd	%xmm14, %xmm15			# ei = e - 0.5*sum

	# b[EINT] = smalle > ei ? smalle : ei
	movapd	%xmm6, %xmm14
	maxsd	%xmm15, %xmm14
	movsd	%xmm14, 40(%r8)

	# advance to next cell
	addq	$48, %rsi
	addq	$48, %r8
	addq	$40, %rcx
	decq	%rdi
	jnz	.Lcell

	addq	$64, %rsp
.Lret:
	ret

	.size	spark_rkupdate, .-spark_rkupdate

	.section	.rodata
	.align	8
.Lhalf:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
