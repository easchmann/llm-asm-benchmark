	.text
	.globl spark_rkupdate
	.type spark_rkupdate, @function
	.p2align 4

spark_rkupdate:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp
	subq	$16, %rsp

	# Save argument pointers
	movq	%rdi, %r12			# n
	movq	%rsi, %r13			# s0
	movq	%rdx, %r14			# s
	movq	%rcx, %r15			# flux

	# Load scalar constants from stack
	movsd	-40(%rbp), %xmm10		# c1
	movsd	-32(%rbp), %xmm11		# c2
	movsd	-24(%rbp), %xmm12		# c3
	movsd	-16(%rbp), %xmm13		# smalldens
	movsd	-8(%rbp), %xmm14		# smalle

	# dt in %r8, dx in %r9
	movsd	%r8, %xmm15			# xmm15 = dt
	movsd	%r9, %xmm1			# xmm1 = dx

	# theta = c3 * dt, gamma = theta / dx
	vmulsd	%xmm12, %xmm15, %xmm0	# theta = c3 * dt
	vdivsd	%xmm0, %xmm1, %xmm15	# gamma = theta / dx (stored in %xmm15)

	# Preload half constant
	movsd	.Lhalf(%rip), %xmm6		# xmm6 = 0.5

L_loop:
	cmpq	$0, %r12
	jle	L_end

	# Component 0: rho~ = c1*rho0 + c2*rho_s + gamma*(Fm- - Fm+)
	movsd	(%r13), %xmm0		# rho0
	movsd	(%r14), %xmm1		# rho_s
	vmulsd	%xmm10, %xmm0, %xmm2		# c1*rho0
	vmulsd	%xmm11, %xmm1, %xmm3		# c2*rho_s
	vaddsd	%xmm2, %xmm3, %xmm2		# c1*rho0 + c2*rho_s
	movsd	(%r15), %xmm3		# Fm-
	movsd	40(%r15), %xmm4		# Fm+
	vsubsd	%xmm4, %xmm3, %xmm3		# Fm- - Fm+
	vmulsd	%xmm15, %xmm3, %xmm3		# gamma*(Fm- - Fm+)
	vaddsd	%xmm2, %xmm3, %xmm0		# rho~

	# Component 1: m~x = c1*(rho0*vx0) + c2*(rho_s*vx_s) + gamma*(Fx- - Fx+)
	movsd	(%r13), %xmm1		# rho0
	movsd	8(%r13), %xmm5		# vx0
	vmulsd	%xmm1, %xmm5, %xmm1		# rho0*vx0
	movsd	(%r14), %xmm2		# rho_s
	movsd	8(%r14), %xmm4		# vx_s
	vmulsd	%xmm2, %xmm4, %xmm2		# rho_s*vx_s
	vmulsd	%xmm10, %xmm1, %xmm3		# c1*(rho0*vx0)
	vmulsd	%xmm11, %xmm2, %xmm7		# c2*(rho_s*vx_s)
	vaddsd	%xmm3, %xmm7, %xmm3		# sum
	movsd	8(%r15), %xmm7		# Fx-
	movsd	48(%r15), %xmm8		# Fx+
	vsubsd	%xmm8, %xmm7, %xmm7		# Fx- - Fx+
	vmulsd	%xmm15, %xmm7, %xmm7		# gamma*(Fx- - Fx+)
	vaddsd	%xmm3, %xmm7, %xmm1		# m~x

	# Component 2: m~y = c1*(rho0*vy0) + c2*(rho_s*vy_s) + gamma*(Fy- - Fy+)
	movsd	(%r13), %xmm2		# rho0
	movsd	16(%r13), %xmm3		# vy0
	vmulsd	%xmm2, %xmm3, %xmm2		# rho0*vy0
	movsd	(%r14), %xmm4		# rho_s
	movsd	16(%r14), %xmm5		# vy_s
	vmulsd	%xmm4, %xmm5, %xmm4		# rho_s*vy_s
	vmulsd	%xmm10, %xmm2, %xmm7		# c1*(rho0*vy0)
	vmulsd	%xmm11, %xmm4, %xmm8		# c2*(rho_s*vy_s)
	vaddsd	%xmm7, %xmm8, %xmm7		# sum
	movsd	16(%r15), %xmm9		# Fy-
	movsd	56(%r15), %xmm8		# Fy+
	vsubsd	%xmm8, %xmm9, %xmm9		# Fy- - Fy+
	vmulsd	%xmm15, %xmm9, %xmm9		# gamma*(Fy- - Fy+)
	vaddsd	%xmm7, %xmm9, %xmm2		# m~y

	# Component 3: m~z = c1*(rho0*vz0) + c2*(rho_s*vz_s) + gamma*(Fz- - Fz+)
	movsd	(%r13), %xmm3		# rho0
	movsd	24(%r13), %xmm4		# vz0
	vmulsd	%xmm3, %xmm4, %xmm3		# rho0*vz0
	movsd	(%r14), %xmm5		# rho_s
	movsd	24(%r14), %xmm7		# vz_s
	vmulsd	%xmm5, %xmm7, %xmm5		# rho_s*vz_s
	vmulsd	%xmm10, %xmm3, %xmm8		# c1*(rho0*vz0)
	vmulsd	%xmm11, %xmm5, %xmm9		# c2*(rho_s*vz_s)
	vaddsd	%xmm8, %xmm9, %xmm8		# sum
	movsd	24(%r15), %xmm9		# Fz-
	movsd	64(%r15), %xmm7		# Fz+
	vsubsd	%xmm7, %xmm9, %xmm9		# Fz- - Fz+
	vmulsd	%xmm15, %xmm9, %xmm9		# gamma*(Fz- - Fz+)
	vaddsd	%xmm8, %xmm9, %xmm3		# m~z

	# Component 4: E~ = c1*(rho0*q0) + c2*(rho_s*q_s) + gamma*(Fe- - Fe+)
	movsd	(%r13), %xmm4		# rho0
	movsd	32(%r13), %xmm5		# q0
	vmulsd	%xmm4, %xmm5, %xmm4		# rho0*q0
	movsd	(%r14), %xmm7		# rho_s
	movsd	32(%r14), %xmm8		# q_s
	vmulsd	%xmm7, %xmm8, %xmm7		# rho_s*q_s
	vmulsd	%xmm10, %xmm4, %xmm9		# c1*(rho0*q0)
	vmulsd	%xmm11, %xmm7, %xmm8		# c2*(rho_s*q_s)
	vaddsd	%xmm9, %xmm8, %xmm9		# sum
	movsd	32(%r15), %xmm8		# Fe-
	movsd	72(%r15), %xmm7		# Fe+
	vsubsd	%xmm7, %xmm8, %xmm8		# Fe- - Fe+
	vmulsd	%xmm15, %xmm8, %xmm8		# gamma*(Fe- - Fe+)
	vaddsd	%xmm9, %xmm8, %xmm4		# E~

	# Now:
	# %xmm0 = rho~
	# %xmm1 = m~x
	# %xmm2 = m~y
	# %xmm3 = m~z
	# %xmm4 = E~

	# rho+ = max(rho~, smalldens)
	vmaxsd	%xmm13, %xmm0, %xmm0		# rho+

	# vx+ = m~x / rho+
	vdivsd	%xmm0, %xmm1, %xmm1		# vx+
	# vy+ = m~y / rho+
	vdivsd	%xmm0, %xmm2, %xmm2		# vy+
	# vz+ = m~z / rho+
	vdivsd	%xmm0, %xmm3, %xmm3		# vz+

	# q+ = max(smalle, E~/rho+)
	vdivsd	%xmm0, %xmm4, %xmm4		# E~/rho+
	vmaxsd	%xmm14, %xmm4, %xmm4		# q+

	# k+ = 0.5 * (vx+^2 + vy+^2 + vz+^2)
	vmulsd	%xmm1, %xmm1, %xmm5		# vx+^2
	vmulsd	%xmm2, %xmm2, %xmm7		# vy+^2
	vmulsd	%xmm3, %xmm3, %xmm8		# vz+^2
	vaddsd	%xmm5, %xmm7, %xmm5		# vx+^2 + vy+^2
	vaddsd	%xmm5, %xmm8, %xmm5		# + vz+^2
	vmulsd	%xmm6, %xmm5, %xmm5		# k+ = 0.5 * sum

	# e+ = max(smalle, q+ - k+)
	vsubsd	%xmm5, %xmm4, %xmm5		# q+ - k+
	vmaxsd	%xmm14, %xmm5, %xmm5		# e+

	# Write results to s[i]: rho+, vx+, vy+, vz+, q+, e+
	movsd	%xmm0, (%r14)		# rho+
	movsd	%xmm1, 8(%r14)		# vx+
	movsd	%xmm2, 16(%r14)		# vy+
	movsd	%xmm3, 24(%r14)		# vz+
	movsd	%xmm4, 32(%r14)		# q+
	movsd	%xmm5, 40(%r14)		# e+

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
.Lhalf:
	.long	0
	.long	0x3fe0000000000000	# 0.5

	.text
	.size spark_rkupdate, .-spark_rkupdate
