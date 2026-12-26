	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function

spark_rkupdate:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	movq	%rsp, %rbp

	# Save double arguments from XMM and stack
	# After 8 pushes, rsp = rbp - 64
	# The original stack layout for double args:
	#   [orig_rsp+0]  = dt     (xmm0 already loaded? No, we need to load from stack)
	#   [orig_rsp+8]  = dx     (xmm1)
	#   [orig_rsp+16] = c1     (xmm2)
	#   [orig_rsp+24] = c2     (xmm3)
	#   [orig_rsp+32] = c3     (xmm4)
	#   [orig_rsp+40] = smalldens (xmm5)
	#   [orig_rsp+48] = smalle  (stack)

	# We'll load from the original stack locations relative to rbp
	# rbp = rsp after pushes = orig_rsp - 64
	# So orig_rsp = rbp + 64
	# dt at [orig_rsp+0] = [rbp+64]
	# dx at [orig_rsp+8] = [rbp+72]
	# c1 at [orig_rsp+16] = [rbp+80]
	# c2 at [orig_rsp+24] = [rbp+88]
	# c3 at [orig_rsp+32] = [rbp+96]
	# smalldens at [orig_rsp+40] = [rbp+104]
	# smalle at [orig_rsp+48] = [rbp+112]

	subq	$160, %rsp

	# Load double arguments from their original stack locations
	movsd	64(%rbp), %xmm0		# dt
	movsd	%xmm0, 0(%rsp)		# store dt
	movsd	72(%rbp), %xmm1		# dx
	movsd	%xmm1, 8(%rsp)		# store dx
	movsd	80(%rbp), %xmm2		# c1
	movsd	%xmm2, 16(%rsp)		# store c1
	movsd	88(%rbp), %xmm3		# c2
	movsd	%xmm3, 24(%rsp)		# store c2
	movsd	96(%rbp), %xmm4		# c3
	movsd	%xmm4, 32(%rsp)		# store c3
	movsd	104(%rbp), %xmm5		# smalldens
	movsd	%xmm5, 40(%rsp)		# store smalldens
	movsd	112(%rbp), %xmm6		# smalle
	movsd	%xmm6, 48(%rsp)		# store smalle

	# Save integer/pointer arguments
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# s0
	movq	%rdx, %r14		# s
	movq	%rcx, %r15		# flux

	# Compute theta = c3 * dt
	movsd	32(%rsp), %xmm0		# c3
	movsd	0(%rsp), %xmm1		# dt
	mulsd	%xmm1, %xmm0		# theta = c3 * dt
	movsd	%xmm0, 56(%rsp)		# store theta

	# Check if n <= 0
	testq	%r12, %r12
	jle	.Ldone

	movq	%r12, %rax		# counter = n

.Lloop:
	decq	%rax		# i = n-1 down to 0

	# Pointers
	movq	%rax, %r8
	imulq	$48, %r8		# 6*8 = 48 bytes offset
	addq	%r13, %r8		# r8 = &s0[6*i]
	movq	%rax, %r9
	imulq	$48, %r9
	addq	%r14, %r9		# r9 = &s[6*i]

	# Flux pointers: face i is at flux[5*i], face i+1 at flux[5*(i+1)]
	# r10 = &flux[5*(i+1)]  (F+)
	movq	%rax, %r10
	addq	$1, %r10
	imulq	$40, %r10		# 5*8 = 40 bytes per face
	addq	%r15, %r10		# r10 = &flux[5*(i+1)]  (F+)
	# F- is at r10 - 40

	# Load s0 values
	movsd	0(%r8), %xmm7		# rho0
	movsd	8(%r8), %xmm8		# vx0
	movsd	16(%r8), %xmm9		# vy0
	movsd	24(%r8), %xmm10		# vz0
	movsd	32(%r8), %xmm11		# q0

	# Load s values (velocities and q_s, but NOT internal energy)
	movsd	0(%r9), %xmm12		# rho_s
	movsd	8(%r9), %xmm13		# vx_s
	movsd	16(%r9), %xmm14		# vy_s
	movsd	24(%r9), %xmm15		# vz_s
	movsd	32(%r9), %xmm1		# q_s

	# Store rho0, rho_s to stack for reuse
	movsd	%xmm7, 64(%rsp)		# rho0
	movsd	%xmm12, 72(%rsp)		# rho_s

	# Load theta, dx, c1, c2
	movsd	56(%rsp), %xmm2		# theta
	movsd	8(%rsp), %xmm3		# dx
	movsd	16(%rsp), %xmm4		# c1
	movsd	24(%rsp), %xmm5		# c2

	# ===== Compute rho~ =====
	# rho~ = c1*rho0 + c2*rho_s - theta*(F+_mass - F-_mass)/dx
	movsd	0(%r10), %xmm0		# F+_mass
	movsd	-40(%r10), %xmm6		# F-_mass
	subsd	%xmm6, %xmm0		# F+_mass - F-_mass
	divsd	%xmm3, %xmm0		# /dx
	mulsd	%xmm2, %xmm0		# theta * (...)

	movsd	64(%rsp), %xmm1		# rho0
	mulsd	%xmm4, %xmm1		# c1 * rho0
	movsd	72(%rsp), %xmm6		# rho_s
	mulsd	%xmm5, %xmm6		# c2 * rho_s
	addsd	%xmm6, %xmm1		# c1*rho0 + c2*rho_s
	subsd	%xmm0, %xmm1		# rho~

	# rho+ = max(rho~, smalldens)
	movsd	40(%rsp), %xmm0		# smalldens
	comisd	%xmm0, %xmm1
	jae	.Lrho_ok
	movsd	%xmm0, %xmm1
.Lrho_ok:
	# xmm1 = rho+
	movsd	%xmm1, 80(%rsp)		# store rho+

	# ===== Compute m~_x =====
	# m~_x = c1*rho0*vx0 + c2*rho_s*vx_s - theta*(F+_xmo - F-_xmo)/dx
	movsd	8(%r10), %xmm0		# F+_xmo
	movsd	-32(%r10), %xmm6		# F-_xmo
	subsd	%xmm6, %xmm0		# F+_xmo - F-_xmo
	divsd	%xmm3, %xmm0		# /dx
	mulsd	%xmm2, %xmm0		# theta * (...)

	movsd	64(%rsp), %xmm1		# rho0
	mulsd	%xmm8, %xmm1		# rho0*vx0
	mulsd	%xmm4, %xmm1		# c1 * rho0*vx0
	movsd	72(%rsp), %xmm6		# rho_s
	mulsd	%xmm13, %xmm6		# rho_s*vx_s
	mulsd	%xmm5, %xmm6		# c2 * rho_s*vx_s
	addsd	%xmm6, %xmm1		# sum
	subsd	%xmm0, %xmm1		# m~_x
	movsd	%xmm1, 88(%rsp)		# store m~_x

	# ===== Compute m~_y =====
	# F+_ymo = flux[5*(i+1)+2] = 16(%r10)
	# F-_ymo = flux[5*i+2] = -24(%r10)
	movsd	16(%r10), %xmm0		# F+_ymo
	movsd	-24(%r10), %xmm6		# F-_ymo
	subsd	%xmm6, %xmm0
	divsd	%xmm3, %xmm0
	mulsd	%xmm2, %xmm0

	movsd	64(%rsp), %xmm1		# rho0
	mulsd	%xmm9, %xmm1		# rho0*vy0
	mulsd	%xmm4, %xmm1
	movsd	72(%rsp), %xmm6		# rho_s
	mulsd	%xmm14, %xmm6		# rho_s*vy_s
	mulsd	%xmm5, %xmm6
	addsd	%xmm6, %xmm1
	subsd	%xmm0, %xmm1
	movsd	%xmm1, 96(%rsp)		# store m~_y

	# ===== Compute m~_z =====
	# F+_zmo = flux[5*(i+1)+3] = 24(%r10)
	# F-_zmo = flux[5*i+3] = -16(%r10)
	movsd	24(%r10), %xmm0		# F+_zmo
	movsd	-16(%r10), %xmm6		# F-_zmo
	subsd	%xmm6, %xmm0
	divsd	%xmm3, %xmm0
	mulsd	%xmm2, %xmm0

	movsd	64(%rsp), %xmm1		# rho0
	mulsd	%xmm10, %xmm1		# rho0*vz0
	mulsd	%xmm4, %xmm1
	movsd	72(%rsp), %xmm6		# rho_s
	mulsd	%xmm15, %xmm6		# rho_s*vz_s
	mulsd	%xmm5, %xmm6
	addsd	%xmm6, %xmm1
	subsd	%xmm0, %xmm1
	movsd	%xmm1, 104(%rsp)		# store m~_z

	# ===== Compute E~ =====
	# E~ = c1*rho0*q0 + c2*rho_s*q_s - theta*(F+_energy - F-_energy)/dx
	movsd	32(%r10), %xmm0		# F+_energy
	movsd	-8(%r10), %xmm6		# F-_energy
	subsd	%xmm6, %xmm0		# F+_energy - F-_energy
	divsd	%xmm3, %xmm0		# /dx
	mulsd	%xmm2, %xmm0		# theta * DF_energy

	# term1 = c1 * rho0 * q0
	movsd	16(%rsp), %xmm1		# c1
	movsd	64(%rsp), %xmm6		# rho0
	mulsd	%xmm6, %xmm1		# c1*rho0
	movsd	32(%r8), %xmm6		# q0
	mulsd	%xmm6, %xmm1		# c1*rho0*q0

	# term2 = c2 * rho_s * q_s
	movsd	24(%rsp), %xmm6		# c2
	movsd	72(%rsp), %xmm7		# rho_s
	mulsd	%xmm7, %xmm6		# c2*rho_s
	movsd	32(%r9), %xmm7		# q_s
	mulsd	%xmm7, %xmm6		# c2*rho_s*q_s

	addsd	%xmm6, %xmm1		# term1 + term2
	subsd	%xmm0, %xmm1		# E~
	movsd	%xmm1, 112(%rsp)		# store E~

	# ===== Compute final values =====
	# u+_x = m~_x / rho+
	movsd	88(%rsp), %xmm0		# m~_x
	movsd	80(%rsp), %xmm1		# rho+
	divsd	%xmm1, %xmm0		# u+_x
	movsd	%xmm0, 120(%rsp)		# store u+_x

	# u+_y = m~_y / rho+
	movsd	96(%rsp), %xmm0		# m~_y
	movsd	80(%rsp), %xmm1		# rho+
	divsd	%xmm1, %xmm0		# u+_y
	movsd	%xmm0, 128(%rsp)		# store u+_y

	# u+_z = m~_z / rho+
	movsd	104(%rsp), %xmm0		# m~_z
	movsd	80(%rsp), %xmm1		# rho+
	divsd	%xmm1, %xmm0		# u+_z
	movsd	%xmm0, 136(%rsp)		# store u+_z

	# q+ = max(smalle, E~ / rho+)
	movsd	112(%rsp), %xmm0		# E~
	movsd	80(%rsp), %xmm1		# rho+
	divsd	%xmm1, %xmm0		# E~/rho+
	movsd	48(%rsp), %xmm1		# smalle
	comisd	%xmm1, %xmm0
	jae	.Lq_ok
	movsd	%xmm1, %xmm0
.Lq_ok:
	# xmm0 = q+
	movsd	%xmm0, 144(%rsp)		# store q+

	# k+ = 0.5 * (u+_x^2 + u+_y^2 + u+_z^2)
	movsd	120(%rsp), %xmm0		# u+_x
	mulsd	%xmm0, %xmm0		# u+_x^2
	movsd	128(%rsp), %xmm1		# u+_y
	mulsd	%xmm1, %xmm1		# u+_y^2
	addsd	%xmm1, %xmm0		# u_x^2 + u_y^2
	movsd	136(%rsp), %xmm1		# u+_z
	mulsd	%xmm1, %xmm1		# u+_z^2
	addsd	%xmm1, %xmm0		# sum of squares
	movsd	.Lhalf(%rip), %xmm1	# 0.5
	mulsd	%xmm0, %xmm1		# k+ = 0.5 * sum

	# e+ = max(smalle, q+ - k+)
	movsd	144(%rsp), %xmm0		# q+
	subsd	%xmm1, %xmm0		# q+ - k+
	movsd	48(%rsp), %xmm1		# smalle
	comisd	%xmm1, %xmm0
	jae	.Le_ok
	movsd	%xmm1, %xmm0
.Le_ok:
	# xmm0 = e+

	# Store results to s[6*i] ... s[6*i+5]
	movsd	80(%rsp), 0(%r9)		# rho+
	movsd	120(%rsp), 8(%r9)		# u+_x
	movsd	128(%rsp), 16(%r9)	# u+_y
	movsd	136(%rsp), 24(%r9)	# u+_z
	movsd	144(%rsp), 32(%r9)	# q+
	movsd	%xmm0, 40(%r9)		# e+

	testq	%rax, %rax
	jne	.Lloop

.Ldone:
	leave
	ret

	.size	spark_rkupdate, .-spark_rkupdate

	.section .rodata
	.align 8
.Lhalf:
	.double	0.5

	.section .note.GNU-stack, "", @progbits
