	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function

spark_rkupdate:
	# xmm0 = c3 * (dt / dx).  Using flux_left - flux_right below
	# incorporates the minus sign in the update formula.
	divsd	%xmm1, %xmm0
	mulsd	%xmm4, %xmm0

	# xmm1 = 0.5, used for the kinetic-energy calculation.
	movsd	.LC_half(%rip), %xmm1

	# Persistent register assignments:
	#   xmm0 = c3 * dt / dx
	#   xmm1 = 0.5
	#   xmm2 = c1
	#   xmm3 = c2
	#   xmm5 = smalldens
	#   xmm6 = smalle

.Lcell_loop:
	# Load the old densities.  They are needed to form all five
	# conserved variables for this cell.
	movsd	0(%rsi), %xmm7		# rho0
	movsd	0(%rdx), %xmm8		# rho

	# W[0] = c1*rho0 + c2*rho
	#        + (c3*dt/dx)*(flux_left_mass - flux_right_mass)
	movapd	%xmm7, %xmm9
	mulsd	%xmm2, %xmm9
	movapd	%xmm8, %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9
	movsd	0(%rcx), %xmm11
	subsd	40(%rcx), %xmm11
	mulsd	%xmm0, %xmm11
	addsd	%xmm11, %xmm9

	# rho' = max(W[0], smalldens)
	maxsd	%xmm5, %xmm9
	movapd	%xmm9, %xmm12		# Keep rho' for all divisions.
	movsd	%xmm12, 0(%rdx)

	# x velocity: form W[1] from rho0*vx0, rho*vx, and mass fluxes.
	movsd	8(%rsi), %xmm9
	mulsd	%xmm7, %xmm9
	mulsd	%xmm2, %xmm9
	movsd	8(%rdx), %xmm10
	mulsd	%xmm8, %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9
	movsd	8(%rcx), %xmm11
	subsd	48(%rcx), %xmm11
	mulsd	%xmm0, %xmm11
	addsd	%xmm11, %xmm9
	divsd	%xmm12, %xmm9
	movapd	%xmm9, %xmm13		# Save vx'.
	movsd	%xmm9, 8(%rdx)

	# y velocity.
	movsd	16(%rsi), %xmm9
	mulsd	%xmm7, %xmm9
	mulsd	%xmm2, %xmm9
	movsd	16(%rdx), %xmm10
	mulsd	%xmm8, %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9
	movsd	16(%rcx), %xmm11
	subsd	56(%rcx), %xmm11
	mulsd	%xmm0, %xmm11
	addsd	%xmm11, %xmm9
	divsd	%xmm12, %xmm9
	movapd	%xmm9, %xmm14		# Save vy'.
	movsd	%xmm9, 16(%rdx)

	# z velocity.
	movsd	24(%rsi), %xmm9
	mulsd	%xmm7, %xmm9
	mulsd	%xmm2, %xmm9
	movsd	24(%rdx), %xmm10
	mulsd	%xmm8, %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9
	movsd	24(%rcx), %xmm11
	subsd	64(%rcx), %xmm11
	mulsd	%xmm0, %xmm11
	addsd	%xmm11, %xmm9
	divsd	%xmm12, %xmm9
	movapd	%xmm9, %xmm15		# Save vz'.
	movsd	%xmm9, 24(%rdx)

	# Total energy: form W[4] from rho0*E0, rho*E, and energy fluxes.
	movsd	32(%rsi), %xmm9
	mulsd	%xmm7, %xmm9
	mulsd	%xmm2, %xmm9
	movsd	32(%rdx), %xmm10
	mulsd	%xmm8, %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9
	movsd	32(%rcx), %xmm11
	subsd	72(%rcx), %xmm11
	mulsd	%xmm0, %xmm11
	addsd	%xmm11, %xmm9

	# E' = max(W[4]/rho', smalle)
	divsd	%xmm12, %xmm9
	maxsd	%xmm6, %xmm9
	movsd	%xmm9, 32(%rdx)

	# e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
	mulsd	%xmm13, %xmm13
	mulsd	%xmm14, %xmm14
	mulsd	%xmm15, %xmm15
	addsd	%xmm14, %xmm13
	addsd	%xmm15, %xmm13
	mulsd	%xmm1, %xmm13
	subsd	%xmm13, %xmm9
	maxsd	%xmm6, %xmm9
	movsd	%xmm9, 40(%rdx)

	# Advance to the next cell and its left face.
	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jne	.Lcell_loop

	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section	.rodata.cst8,"aM",@progbits,8
	.align	8
.LC_half:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
