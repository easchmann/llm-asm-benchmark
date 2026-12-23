	.text
	.globl spark_rkupdate
	.type spark_rkupdate, @function
	.p2align 4

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# System V AMD64:
#   %rdi = n
#   %rsi = s0
#   %rdx = s
#   %rcx = flux
#   %r8  = dt
#   %r9  = dx
#   [rsp+8]  = c1
#   [rsp+16] = c2
#   [rsp+24] = c3
#   [rsp+32] = smalldens
#   [rsp+40] = smalle

spark_rkupdate:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp
	subq	$48, %rsp

	# Save argument pointers
	movq	%rdi, %r12			# n
	movq	%rsi, %r13			# s0
	movq	%rdx, %r14			# s
	movq	%rcx, %r15			# flux

	# Load scalar constants from stack
	# [rbp+8]  = c1
	# [rbp+16] = c2
	# [rbp+24] = c3
	# [rbp+32] = smalldens
	# [rbp+40] = smalle

	movsd	[rbp+8], %xmm10		# c1
	movsd	[rbp+16], %xmm11		# c2
	movsd	[rbp+24], %xmm12		# c3
	movsd	[rbp+32], %xmm13		# smalldens
	movsd	[rbp+40], %xmm14		# smalle

	# dt in %r8, dx in %r9
	movsd	%r8, %xmm15			# xmm15 = dt
	movsd	%r9, %xmm1			# xmm1 = dx

	# theta = c3 * dt
	vmulsd	%xmm12, %xmm15, %xmm0	# xmm0 = c3 * dt = theta

	# gamma = theta / dx
	vdivsd	%xmm0, %xmm0, %xmm1	# xmm0 = gamma

	# Store gamma in a dedicated register
	movsd	%xmm0, %xmm5			# gamma in xmm5

L_loop:
	cmpq	$0, %r12
	jle	L_end

	# Compute U[0] = c1*rho0 + c2*rho_s + gamma*(Fm- - Fm+)
	movsd	[r13], %xmm0		# rho0
	movsd	[r14], %xmm1		# rho_s
	vmulsd	%xmm0, %xmm0, %xmm10	# c1*rho0
	vmulsd	%xmm1, %xmm1, %xmm11	# c2*rho_s
	vaddsd	%xmm0, %xmm0, %xmm1	# c1*rho0 + c2*rho_s
	movsd	[r15], %xmm1		# Fm-
	movsd	[r15+40], %xmm2		# Fm+
	vsubsd	%xmm1, %xmm1, %xmm2	# Fm- - Fm+
	vmulsd	%xmm1, %xmm1, %xmm5	# gamma*(Fm- - Fm+)
	vaddsd	%xmm0, %xmm0, %xmm1	# U[0] = rho~
	movsd	%xmm0, [rbp-8]		# store rho~

	# Compute U[1] = c1*rho0*vx0 + c2*rho_s*vx_s + gamma*(Fx- - Fx+)
	movsd	[r13], %xmm0		# rho0
	movsd	[r13+8], %xmm1		# vx0
	vmulsd	%xmm0, %xmm0, %xmm1	# rho0*vx0
	movsd	[r14], %xmm2		# rho_s
	movsd	[r14+8], %xmm3		# vx_s
	vmulsd	%xmm2, %xmm2, %xmm3	# rho_s*vx_s
	vmulsd	%xmm0, %xmm0, %xmm10	# c1*rho0*vx0
	vmulsd	%xmm2, %xmm2, %xmm11	# c2*rho_s*vx_s
	vaddsd	%xmm0, %xmm0, %xmm2	# sum
	movsd	[r15+8], %xmm2		# Fx-
	movsd	[r15+48], %xmm3		# Fx+
	vsubsd	%xmm2, %xmm2, %xmm3	# Fx- - Fx+
	vmulsd	%xmm2, %xmm2, %xmm5	# gamma*(Fx- - Fx+)
	vaddsd	%xmm0, %xmm0, %xmm2	# U[1] = m~x
	movsd	%xmm0, [rbp-16]		# store m~x

	# Compute U[2] = c1*rho0*vy0 + c2*rho_s*vy_s + gamma*(Fy- - Fy+)
	movsd	[r13], %xmm0		# rho0
	movsd	[r13+16], %xmm1		# vy0
	vmulsd	%xmm0, %xmm0, %xmm1	# rho0*vy0
	movsd	[r14], %xmm2		# rho_s
	movsd	[r14+16], %xmm3		# vy_s
	vmulsd	%xmm2, %xmm2, %xmm3	# rho_s*vy_s
	vmulsd	%xmm0, %xmm0, %xmm10	# c1*rho0*vy0
	vmulsd	%xmm2, %xmm2, %xmm11	# c2*rho_s*vy_s
	vaddsd	%xmm0, %xmm0, %xmm2
	movsd	[r15+16], %xmm2		# Fy-
	movsd	[r15+56], %xmm3		# Fy+
	vsubsd	%xmm2, %xmm2, %xmm3
	vmulsd	%xmm2, %xmm2, %xmm5
	vaddsd	%xmm0, %xmm0, %xmm2	# U[2] = m~y
	movsd	%xmm0, [rbp-24]		# store m~y

	# Compute U[3] = c1*rho0*vz0 + c2*rho_s*vz_s + gamma*(Fz- - Fz+)
	movsd	[r13], %xmm0		# rho0
	movsd	[r13+24], %xmm1		# vz0
	vmulsd	%xmm0, %xmm0, %xmm1	# rho0*vz0
	movsd	[r14], %xmm2		# rho_s
	movsd	[r14+24], %xmm3		# vz_s
	vmulsd	%xmm2, %xmm2, %xmm3	# rho_s*vz_s
	vmulsd	%xmm0, %xmm0, %xmm10	# c1*rho0*vz0
	vmulsd	%xmm2, %xmm2, %xmm11	# c2*rho_s*vz_s
	vaddsd	%xmm0, %xmm0, %xmm2
	movsd	[r15+24], %xmm2		# Fz-
	movsd	[r15+64], %xmm3		# Fz+
	vsubsd	%xmm2, %xmm2, %xmm3
	vmulsd	%xmm2, %xmm2, %xmm5
	vaddsd	%xmm0, %xmm0, %xmm2	# U[3] = m~z
	movsd	%xmm0, [rbp-32]		# store m~z

	# Compute U[4] = c1*rho0*q0 + c2*rho_s*q_s + gamma*(Fe- - Fe+)
	movsd	[r13], %xmm0		# rho0
	movsd	[r13+32], %xmm1		# q0
	vmulsd	%xmm0, %xmm0, %xmm1	# rho0*q0
	movsd	[r14], %xmm2		# rho_s
	movsd	[r14+32], %xmm3		# q_s
	vmulsd	%xmm2, %xmm2, %xmm3	# rho_s*q_s
	vmulsd	%xmm0, %xmm0, %xmm10	# c1*rho0*q0
	vmulsd	%xmm2, %xmm2, %xmm11	# c2*rho_s*q_s
	vaddsd	%xmm0, %xmm0, %xmm2
	movsd	[r15+32], %xmm2		# Fe-
	movsd	[r15+72], %xmm3		# Fe+
	vsubsd	%xmm2, %xmm2, %xmm3
	vmulsd	%xmm2, %xmm2, %xmm5
	vaddsd	%xmm0, %xmm0, %xmm2	# U[4] = E~
	movsd	%xmm0, [rbp-40]		# store E~

	# Now: rho~ in [rbp-8], m~x in [rbp-16], m~y in [rbp-24], m~z in [rbp-32], E~ in [rbp-40]

	# rho+ = max(rho~, smalldens)
	movsd	[rbp-8], %xmm0		# rho~
	vmaxsd	%xmm0, %xmm0, %xmm13	# rho+

	# vx+ = m~x / rho+
	movsd	[rbp-16], %xmm1
	vdivsd	%xmm1, %xmm1, %xmm0	# vx+

	# vy+ = m~y / rho+
	movsd	[rbp-24], %xmm2
	vdivsd	%xmm2, %xmm2, %xmm0	# vy+

	# vz+ = m~z / rho+
	movsd	[rbp-32], %xmm3
	vdivsd	%xmm3, %xmm3, %xmm0	# vz+

	# q+ = max(smalle, E~/rho+)
	movsd	[rbp-40], %xmm4
	vdivsd	%xmm4, %xmm4, %xmm0	# E~/rho+
	vmaxsd	%xmm4, %xmm4, %xmm14	# q+

	# Store q+ temporarily
	movsd	%xmm4, [rbp-48]		# save q+

	# k+ = 0.5 * (vx+^2 + vy+^2 + vz+^2)
	vmulsd	%xmm6, %xmm1, %xmm1		# vx+^2
	vmulsd	%xmm7, %xmm2, %xmm2		# vy+^2
	vmulsd	%xmm8, %xmm3, %xmm3		# vz+^2
	vaddsd	%xmm6, %xmm6, %xmm7
	vaddsd	%xmm6, %xmm6, %xmm8
	vmulsd	%xmm6, %xmm6, [Lhalf]	# k+

	# e+ = max(smalle, q+ - k+)
	movsd	[rbp-48], %xmm4		# reload q+
	vsubsd	%xmm4, %xmm4, %xmm6	# q+ - k+
	vmaxsd	%xmm4, %xmm4, %xmm14	# e+

	# Write results to s[i]: rho+, vx+, vy+, vz+, q+, e+
	movsd	[r14], %xmm0		# rho+
	movsd	[r14+8], %xmm1		# vx+
	movsd	[r14+16], %xmm2		# vy+
	movsd	[r14+24], %xmm3		# vz+
	movsd	[r14+32], [rbp-48]	# q+
	movsd	[r14+40], %xmm4		# e+

	# Advance pointers
	addq	$48, %r13
	addq	$48, %r14
	addq	$40, %r15
	decq	%r12
	jmp	L_loop

L_end:
	leave
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.section .rodata
	.align 8
Lhalf:
	.long	0
	.long	0x3fe0000000000000	# 0.5

	.text
	.size spark_rkupdate, .-spark_rkupdate
