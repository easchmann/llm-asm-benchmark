	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function

# void spark_rkupdate(long n, const double *s0, double *s,
#                     const double *flux, double dt, double dx,
#                     double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# Integer/pointer arguments:
#   rdi = n, rsi = s0, rdx = s, rcx = flux
# Floating-point arguments:
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
#   xmm5 = smalldens, xmm6 = smalle

spark_rkupdate:
	# xmm0 = theta/dx = (dt*c3)/dx.  Thus the flux contribution is
	# xmm0 * (F_left - F_right), which is theta*(-DF).
	mulsd	%xmm4, %xmm0
	divsd	%xmm1, %xmm0

	# c3 is no longer needed; keep 1/2 in xmm4 for the kinetic energy.
	movsd	.LC_half(%rip), %xmm4

	.p2align	4
.Lcell_loop:
	# Form a*rho0 and b*rhos once.  These are also the coefficients
	# of all the other conservative variables for their respective states.
	movsd	0(%rsi), %xmm7		# rho0
	mulsd	%xmm2, %xmm7		# xmm7 = a*rho0
	movsd	0(%rdx), %xmm8		# rhos
	mulsd	%xmm3, %xmm8		# xmm8 = b*rhos

	# rho_tilde = a*rho0 + b*rhos + theta*(-DF_mass)
	movsd	%xmm7, %xmm9
	addsd	%xmm8, %xmm9
	movsd	0(%rcx), %xmm10
	subsd	40(%rcx), %xmm10
	mulsd	%xmm0, %xmm10
	addsd	%xmm10, %xmm9

	# rho+ and its output value
	maxsd	%xmm5, %xmm9
	movsd	%xmm9, 0(%rdx)

	# x-momentum and x-velocity
	movsd	8(%rsi), %xmm10
	mulsd	%xmm7, %xmm10		# a*rho0*vx0
	movsd	8(%rdx), %xmm11
	mulsd	%xmm8, %xmm11		# b*rhos*vxs
	addsd	%xmm11, %xmm10
	movsd	8(%rcx), %xmm11
	subsd	48(%rcx), %xmm11
	mulsd	%xmm0, %xmm11
	addsd	%xmm11, %xmm10
	divsd	%xmm9, %xmm10		# ux+
	movsd	%xmm10, 8(%rdx)

	# Start |u+|^2 with ux+^2.
	mulsd	%xmm10, %xmm10
	movsd	%xmm10, %xmm15

	# y-momentum and y-velocity
	movsd	16(%rsi), %xmm10
	mulsd	%xmm7, %xmm10
	movsd	16(%rdx), %xmm11
	mulsd	%xmm8, %xmm11
	addsd	%xmm11, %xmm10
	movsd	16(%rcx), %xmm11
	subsd	56(%rcx), %xmm11
	mulsd	%xmm0, %xmm11
	addsd	%xmm11, %xmm10
	divsd	%xmm9, %xmm10		# uy+
	movsd	%xmm10, 16(%rdx)
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm15

	# z-momentum and z-velocity
	movsd	24(%rsi), %xmm10
	mulsd	%xmm7, %xmm10
	movsd	24(%rdx), %xmm11
	mulsd	%xmm8, %xmm11
	addsd	%xmm11, %xmm10
	movsd	24(%rcx), %xmm11
	subsd	64(%rcx), %xmm11
	mulsd	%xmm0, %xmm11
	addsd	%xmm11, %xmm10
	divsd	%xmm9, %xmm10		# uz+
	movsd	%xmm10, 24(%rdx)
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm15		# xmm15 = |u+|^2

	# Total-energy conservative variable and q+
	movsd	32(%rsi), %xmm10
	mulsd	%xmm7, %xmm10		# a*rho0*q0
	movsd	32(%rdx), %xmm11
	mulsd	%xmm8, %xmm11		# b*rhos*qs
	addsd	%xmm11, %xmm10
	movsd	32(%rcx), %xmm11
	subsd	72(%rcx), %xmm11
	mulsd	%xmm0, %xmm11
	addsd	%xmm11, %xmm10		# E_tilde
	divsd	%xmm9, %xmm10
	maxsd	%xmm6, %xmm10		# q+ = max(e_min, E_tilde/rho+)
	movsd	%xmm10, 32(%rdx)

	# e+ = max(e_min, q+ - (1/2)*|u+|^2)
	mulsd	%xmm4, %xmm15
	subsd	%xmm15, %xmm10
	maxsd	%xmm6, %xmm10
	movsd	%xmm10, 40(%rdx)

	# Advance by one cell and one flux face.
	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jnz	.Lcell_loop

	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section	.rodata
	.p2align	3
.LC_half:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
