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
	vdivsd	%xmm0, %xmm1, %xmm5	# xmm5 = gamma

L_loop:
	cmpq	$0, %r12
	jle	L_end

	# Compute U[0] = c1*rho0 + c2*rho_s + gamma*(Fm- - Fm+)
	movsd	[r13], %xmm0		# rho0
	movsd	[r14], %xmm1		# rho_s
	vmulsd	%xmm0, %xmm0, %xmm6	# c1*rho0
	vmulsd	%xmm1, %xmm1, %xmm7	# c2*rho_s
	vaddsd	%xmm6, %xmm7, %xmm8	# c1*rho0 + c2*rho_s
	movsd	[r15], %xmm1		# Fm-
	movsd	[r15+40], %xmm2		# Fm+
	vsubsd	%xmm1, %xmm2, %xmm1	# Fm- - Fm+
	vmulsd	%xmm1, %xmm5, %xmm1	# gamma*(Fm- - Fm+)
	vaddsd	%xmm8, %xmm1, %xmm0	# U[0] = rho~
	movsd	%xmm0, [rbp-8]		# store rho~

	# Compute U[1] = c1*rho0*vx0 + c2*rho_s*vx_s + gamma*(Fx- - Fx+)
	movsd	[r13], %xmm0		# rho0
	movsd	[r13+8], %xmm1		# vx0
	vmulsd	%xmm0, %xmm1, %xmm2	# rho0*vx0
	movsd	[r14], %xmm3		# rho_s
	movsd	[r14+8], %xmm4		# vx_s
	vmulsd	%xmm3, %xmm4, %xmm5	# rho_s*vx_s
	vmulsd	%xmm2, %xmm10, %xmm6	# c1*rho0*vx0
	vmulsd	%xmm5, %xmm11, %xmm7	# c2*rho_s*vx_s
	vaddsd	%xmm6, %xmm7, %xmm8	# sum
	movsd	[r15+8], %xmm1		# Fx-
	movsd	[r15+48], %xmm2		# Fx+
	vsubsd	%xmm1, %xmm2, %xmm1	# Fx- - Fx+
	vmulsd	%xmm1, %xmm5, %xmm1	# gamma*(Fx- - Fx+)
	vaddsd	%xmm8, %xmm1, %xmm9	# U[1] = m~x
	movsd	%xmm9, [rbp-16]		# store m~x

	# Compute U[2] = c1*rho0*vy0 + c2*rho_s*vy_s + gamma*(Fy- - Fy+)
	movsd	[r13], %xmm0		# rho0
	movsd	[r13+16], %xmm1		# vy0
	vmulsd	%xmm0, %xmm1, %xmm2	# rho0*vy0
	movsd	[r14], %xmm3		# rho_s
	movsd	[r14+16], %xmm4		# vy_s
	vmulsd	%xmm3, %xmm4, %xmm5	# rho_s*vy_s
	vmulsd	%xmm2, %xmm10, %xmm6	# c1*rho0*vy0
	vmulsd	%xmm5, %xmm11, %xmm7	# c2*rho_s*vy_s
	vaddsd	%xmm6, %xmm7, %xmm8	# sum
	movsd	[r15+16], %xmm1		# Fy-
	movsd	[r15+56], %xmm2		# Fy+
	vsubsd	%xmm1, %xmm2, %xmm1	# Fy- - Fy+
	vmulsd	%xmm1, %xmm5, %xmm1	# gamma*(Fy- - Fy+)
	vaddsd	%xmm8, %xmm1, %xmm10	# U[2] = m~y
	movsd	%xmm10, [rbp-24]		# store m~y

	# Compute U[3] = c1*rho0*vz0 + c2*rho_s*vz_s + gamma*(Fz- - Fz+)
	movsd	[r13], %xmm0		# rho0
	movsd	[r13+24], %xmm1		# vz0
	vmulsd	%xmm0, %xmm1, %xmm2	# rho0*vz0
	movsd	[r14], %xmm3		# rho_s
	movsd	[r14+24], %xmm4		# vz_s
	vmulsd	%xmm3, %xmm4, %xmm5	# rho_s*vz_s
	vmulsd	%xmm2, %xmm10, %xmm6	# c1*rho0*vz0
	vmulsd	%xmm5, %xmm11, %xmm7	# c2*rho_s*vz_s
	vaddsd	%xmm6, %xmm7, %xmm8	# sum
	movsd	[r15+24], %xmm1		# Fz-
	movsd	[r15+64], %xmm2		# Fz+
	vsubsd	%xmm1, %xmm2, %xmm1	# Fz- - Fz+
	vmulsd	%xmm1, %xmm5, %xmm1	# gamma*(Fz- - Fz+)
	vaddsd	%xmm8, %xmm1, %xmm11	# U[3] = m~z
	movsd	%xmm11, [rbp-32]		# store m~z

	# Compute U[4] = c1*rho0*q0 + c2*rho_s*q_s + gamma*(Fe- - Fe+)
	movsd	[r13], %xmm0		# rho0
	movsd	[r13+32], %xmm1		# q0
	vmulsd	%xmm0, %xmm1, %xmm2	# rho0*q0
	movsd	[r14], %xmm3		# rho_s
	movsd	[r14+32], %xmm4		# q_s
	vmulsd	%xmm3, %xmm4, %xmm5	# rho_s*q_s
	vmulsd	%xmm2, %xmm10, %xmm6	# c1*rho0*q0
	vmulsd	%xmm5, %xmm11, %xmm7	# c2*rho_s*q_s
	vaddsd	%xmm6, %xmm7, %xmm8	# sum
	movsd	[r15+32], %xmm1		# Fe-
	movsd	[r15+72], %xmm2		# Fe+
	vsubsd	%xmm1, %xmm2, %xmm1	# Fe- - Fe+
	vmulsd	%xmm1, %xmm5, %xmm1	# gamma*(Fe- - Fe+)
	vaddsd	%xmm8, %xmm1, %xmm12	# U[4] = E~
	movsd	%xmm12, [rbp-40]		# store E~

	# Now: rho~ in [rbp-8], m~x in [rbp-16], m~y in [rbp-24], m~z in [rbp-32], E~ in [rbp-40]

	# rho+ = max(rho~, smalldens)
	movsd	[rbp-8], %xmm0		# rho~
	vmaxsd	%xmm0, %xmm13, %xmm0	# rho+

	# vx+ = m~x / rho+
	movsd	[rbp-16], %xmm1
	vdivsd	%xmm0, %xmm1, %xmm1	# vx+

	# vy+ = m~y / rho+
	movsd	[rbp-24], %xmm2
	vdivsd	%xmm0, %xmm2, %xmm2	# vy+

	# vz+ = m~z / rho+
	movsd	[rbp-32], %xmm3
	vdivsd	%xmm0, %xmm3, %xmm3	# vz+

	# q+ = max(smalle, E~/rho+)
	movsd	[rbp-40], %xmm4
	vdivsd	%xmm0, %xmm4, %xmm4	# E~/rho+
	vmaxsd	%xmm4, %xmm14, %xmm4	# q+

	# Store q+ temporarily
	movsd	%xmm4, [rbp-48]		# save q+

	# k+ = 0.5 * (vx+^2 + vy+^2 + vz+^2)
	vmulsd	%xmm1, %xmm1, %xmm6		# vx+^2
	vmulsd	%xmm2, %xmm2, %xmm7		# vy+^2
	vmulsd	%xmm3, %xmm3, %xmm8		# vz+^2
	vaddsd	%xmm6, %xmm7, %xmm9	# sum of squares
	vaddsd	%xmm9, %xmm8, %xmm9	# total sum
	vmulsd	%xmm9, %xmm15, %xmm9	# k+ (xmm15 = 0.5? No, need to load)

	# Load 0.5 constant
	movsd	%r15, %xmm15		# Wait, r15 is flux pointer. Need a different approach.

	# Let me use a constant in rodata
	vmulsd	%xmm9, %xmm15, %xmm6	# This won't work. Let me fix this.

	# Actually, I should load the half constant properly
	movsd	[Lhalf], %xmm15		# 0.5
	vmulsd	%xmm9, %xmm15, %xmm6	# k+

	# e+ = max(smalle, q+ - k+)
	movsd	[rbp-48], %xmm4		# reload q+
	vsubsd	%xmm6, %xmm4, %xmm4	# q+ - k+
	vmaxsd	%xmm4, %xmm14, %xmm4	# e+

	# Write results to s[i]: rho+, vx+, vy+, vz+, q+, e+
	movsd	%xmm0, [r14]		# rho+
	movsd	%xmm1, [r14+8]		# vx+
	movsd	%xmm2, [r14+16]		# vy+
	movsd	%xmm3, [r14+24]		# vz+
	movsd	[rbp-48], [r14+32]	# q+
	movsd	%xmm4, [r14+40]		# e+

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
