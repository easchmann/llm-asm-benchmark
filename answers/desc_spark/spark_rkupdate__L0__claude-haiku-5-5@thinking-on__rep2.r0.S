	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function

# Arguments (System V):
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#   xmm5 = smalldens, xmm6 = smalle
#
# Register use inside the loop:
#   xmm0  r = dt/dx          xmm1  old density b[0]
#   xmm2-4 c1, c2, c3        xmm5  smalldens    xmm6  smalle
#   xmm7  old density a[0]   xmm8-12 u[0..4]    xmm13-15 scratch
#
# Floating-point operation order follows the C reference, so results
# should match it bit-for-bit (no FMA is used).
# c3 * -(t) is computed as (...) - c3*t, which is the same IEEE operation.

spark_rkupdate:
	testq	%rdi, %rdi
	jle	.Ldone

	divsd	%xmm1, %xmm0			# xmm0 = r = dt / dx

.Lloop:
	movsd	(%rsi), %xmm7			# a[DENS]
	movsd	(%rdx), %xmm1			# b[DENS] (old value, read before any store)

	# u[0] = c1*a0 + c2*b0 - c3*(r*(fr[0]-fl[0]))
	movapd	%xmm7, %xmm13
	mulsd	%xmm2, %xmm13			# c1 * u0[0]
	movapd	%xmm1, %xmm14
	mulsd	%xmm3, %xmm14			# c2 * us[0]
	addsd	%xmm14, %xmm13
	movsd	40(%rcx), %xmm14		# fr[0]
	subsd	0(%rcx), %xmm14			# fr[0] - fl[0]
	mulsd	%xmm0, %xmm14			# r * (...)
	mulsd	%xmm4, %xmm14			# c3 * (...)
	subsd	%xmm14, %xmm13
	movapd	%xmm13, %xmm8

	# u[1..4] (macro: offset in bytes within the cell, destination register)
	COMP	8,  %xmm9
	COMP	16, %xmm10
	COMP	24, %xmm11
	COMP	32, %xmm12

	# rho = u0 > smalldens ? u0 : smalldens
	maxsd	%xmm5, %xmm8

	# vx, vy, vz, e raw
	divsd	%xmm8, %xmm9
	divsd	%xmm8, %xmm10
	divsd	%xmm8, %xmm11
	divsd	%xmm8, %xmm12

	# e = smalle > e ? smalle : e   (kept in xmm13)
	movapd	%xmm6, %xmm13
	maxsd	%xmm12, %xmm13

	# ei = e - 0.5 * (vx*vx + vy*vy + vz*vz)
	movapd	%xmm9, %xmm14
	mulsd	%xmm9, %xmm14			# vx*vx
	movapd	%xmm10, %xmm15
	mulsd	%xmm10, %xmm15			# vy*vy
	addsd	%xmm15, %xmm14
	movapd	%xmm11, %xmm15
	mulsd	%xmm11, %xmm15			# vz*vz
	addsd	%xmm15, %xmm14
	movsd	.Lhalf(%rip), %xmm15
	mulsd	%xmm15, %xmm14			# 0.5 * (...)
	movapd	%xmm13, %xmm15
	subsd	%xmm14, %xmm15			# ei = e - 0.5*(...)

	# eint = smalle > ei ? smalle : ei
	movapd	%xmm6, %xmm14
	maxsd	%xmm15, %xmm14

	# store results (all reads from s are complete at this point)
	movsd	%xmm8,  0(%rdx)			# DENS
	movsd	%xmm9,  8(%rdx)			# VELX
	movsd	%xmm10, 16(%rdx)		# VELY
	movsd	%xmm11, 24(%rdx)		# VELZ
	movsd	%xmm13, 32(%rdx)		# ENER
	movsd	%xmm14, 40(%rdx)		# EINT

	addq	$48, %rsi			# next cell of s0
	addq	$48, %rdx			# next cell of s
	addq	$40, %rcx			# next face (5 doubles)
	decq	%rdi
	jnz	.Lloop

.Ldone:
	ret

# Per-component update for v = 1..4.
# \off  : byte offset of component v (8, 16, 24, 32)
# \dst  : destination xmm register for u[v]
	.macro COMP off, dst
	movsd	\off(%rsi), %xmm13		# a[v]
	mulsd	%xmm7, %xmm13			# u0[v] = a[v] * a[DENS]
	mulsd	%xmm2, %xmm13			# c1 * u0[v]
	movsd	\off(%rdx), %xmm14		# b[v]
	mulsd	%xmm1, %xmm14			# us[v] = b[v] * b[DENS]
	mulsd	%xmm3, %xmm14			# c2 * us[v]
	addsd	%xmm14, %xmm13
	movsd	(\off+40)(%rcx), %xmm14		# fr[v]
	subsd	\off(%rcx), %xmm14		# fr[v] - fl[v]
	mulsd	%xmm0, %xmm14			# r * (...)
	mulsd	%xmm4, %xmm14			# c3 * (...)
	subsd	%xmm14, %xmm13
	movapd	%xmm13, \dst
	.endm

	.section .rodata
	.align	8
.Lhalf:
	.double	0.5

	.size	spark_rkupdate, .-spark_rkupdate

	.section .note.GNU-stack,"",@progbits
