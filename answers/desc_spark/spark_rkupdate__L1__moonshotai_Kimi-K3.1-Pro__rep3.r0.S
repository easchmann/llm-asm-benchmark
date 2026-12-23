	.section	.rodata
	.p2align	3
.LC_half:
	.double	0.5

	.text
	.p2align	4
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
spark_rkupdate:
	# Arguments:
	#   rdi = n, rsi = s0, rdx = s, rcx = flux
	#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
	#   xmm5 = smalldens, xmm6 = smalle
	#
	# Keep dt/dx in xmm0 throughout the loop.
	divsd	%xmm1, %xmm0

	testq	%rdi, %rdi
	jle	.Ldone

	.p2align	4
.Lcell_loop:
	# xmm12 = rho0, xmm13 = rho
	movsd	0(%rsi), %xmm12
	movsd	0(%rdx), %xmm13

	# W[0] = c1*rho0 + c2*rho
	#        - c3*(dt/dx)*(right mass flux - left mass flux)
	movsd	%xmm12, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm13, %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm7
	movsd	40(%rcx), %xmm1
	subsd	0(%rcx), %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	%xmm4, %xmm1
	subsd	%xmm1, %xmm7

	# W[1]: x-momentum
	movsd	8(%rsi), %xmm8
	mulsd	%xmm12, %xmm8
	mulsd	%xmm2, %xmm8
	movsd	8(%rdx), %xmm1
	mulsd	%xmm13, %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm8
	movsd	48(%rcx), %xmm1
	subsd	8(%rcx), %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	%xmm4, %xmm1
	subsd	%xmm1, %xmm8

	# W[2]: y-momentum
	movsd	16(%rsi), %xmm9
	mulsd	%xmm12, %xmm9
	mulsd	%xmm2, %xmm9
	movsd	16(%rdx), %xmm1
	mulsd	%xmm13, %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm9
	movsd	56(%rcx), %xmm1
	subsd	16(%rcx), %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	%xmm4, %xmm1
	subsd	%xmm1, %xmm9

	# W[3]: z-momentum
	movsd	24(%rsi), %xmm10
	mulsd	%xmm12, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	24(%rdx), %xmm1
	mulsd	%xmm13, %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm10
	movsd	64(%rcx), %xmm1
	subsd	24(%rcx), %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	%xmm4, %xmm1
	subsd	%xmm1, %xmm10

	# W[4]: total energy density
	movsd	32(%rsi), %xmm11
	mulsd	%xmm12, %xmm11
	mulsd	%xmm2, %xmm11
	movsd	32(%rdx), %xmm1
	mulsd	%xmm13, %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm11
	movsd	72(%rcx), %xmm1
	subsd	32(%rcx), %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	%xmm4, %xmm1
	subsd	%xmm1, %xmm11

	# rho' = max(W[0], smalldens)
	maxsd	%xmm5, %xmm7

	# New velocities and total energy per unit mass.
	divsd	%xmm7, %xmm8
	divsd	%xmm7, %xmm9
	divsd	%xmm7, %xmm10
	divsd	%xmm7, %xmm11
	maxsd	%xmm6, %xmm11

	# Store density, velocities, and total energy.
	movsd	%xmm7, 0(%rdx)
	movsd	%xmm8, 8(%rdx)
	movsd	%xmm9, 16(%rdx)
	movsd	%xmm10, 24(%rdx)
	movsd	%xmm11, 32(%rdx)

	# xmm1 = vx'^2 + vy'^2 + vz'^2
	movapd	%xmm8, %xmm1
	mulsd	%xmm8, %xmm1
	movapd	%xmm9, %xmm15
	mulsd	%xmm9, %xmm15
	addsd	%xmm15, %xmm1
	movapd	%xmm10, %xmm15
	mulsd	%xmm10, %xmm15
	addsd	%xmm15, %xmm1

	# e' = max(E' - 0.5*(velocity squared sum), smalle)
	mulsd	.LC_half(%rip), %xmm1
	movapd	%xmm11, %xmm15
	subsd	%xmm1, %xmm15
	maxsd	%xmm6, %xmm15
	movsd	%xmm15, 40(%rdx)

	# Advance by one cell and one flux face.
	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jne	.Lcell_loop

.Ldone:
	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section	.note.GNU-stack,"",@progbits
