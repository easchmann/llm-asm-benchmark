	.text
	.globl spark_rkupdate
	.type spark_rkupdate, @function
	.p2align 4

spark_rkupdate:
	# Integer args: rdi=n, rsi=s0, rdx=s, rcx=flux
	# Float args: xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	# Save callee-saved XMM registers we will clobber:
	# We use xmm6-xmm23. Only xmm6-xmm15 are callee-saved.
	# But to be safe and simple, let's save xmm6 through xmm15 if we clobber them.
	# Actually, we'll use xmm16+ for locals where possible, but we need to hold many values.
	# Let's save the callee-saved xmm registers we use.
	# We'll use xmm16-xmm23 for temporaries (caller-saved, no need to save).
	# But we need to save xmm6, xmm7, xmm8, xmm9, xmm10, xmm11, xmm12, xmm13, xmm14, xmm15
	# if we overwrite them. Let's just avoid using them or save/restore.

	# Let's map out register usage carefully:
	# r12 = n
	# r13 = s0
	# r14 = s
	# r15 = flux
	# rbx = loop index i
	#
	# XMM:
	# xmm16 = factor (c3*dt/dx)
	# xmm17 = c1
	# xmm18 = c2
	# xmm19 = smalldens
	# xmm20 = smalle
	#
	# We'll load arguments into these safe registers.

	movapd	%xmm0, %xmm16	# dt -> xmm16 (temporarily)
	mulsd	%xmm4, %xmm16	# dt * c3
	divsd	%xmm1, %xmm16	# factor = c3*dt/dx

	movapd	%xmm2, %xmm17	# c1
	movapd	%xmm3, %xmm18	# c2
	movapd	%xmm5, %xmm19	# smalldens
	movapd	%xmm6, %xmm20	# smalle

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# s0
	movq	%rdx, %r14		# s
	movq	%rcx, %r15		# flux

	movq	$0, %rbx		# i = 0

.Lloop_start:
	cmpq	%r12, %rbx
	jge	.Lloop_end

	# Compute offsets
	movq	%rbx, %rax
	imulq	$6, %rax
	leaq	(%r13, %rax), %rax	# s0_ptr
	leaq	(%r14, %rax), %rcx	# s_ptr

	# Flux pointers
	movq	%rbx, %rax
	imulq	$5, %rax
	leaq	(%r15, %rax), %r8		# flux_left_ptr
	leaq	5(%r8), %r9			# flux_right_ptr

	# Load s0 values (6 doubles, we need first 5)
	movsd	0(%rax), %xmm0	# rho0
	movsd	8(%rax), %xmm1	# u0
	movsd	16(%rax), %xmm2	# v0
	movsd	24(%rax), %xmm3	# w0
	movsd	32(%rax), %xmm4	# e0_total

	# Compute conserved values for s0
	mulsd	%xmm0, %xmm1	# px0 = rho0 * u0
	mulsd	%xmm0, %xmm2	# py0 = rho0 * v0
	mulsd	%xmm0, %xmm3	# pz0 = rho0 * w0
	mulsd	%xmm0, %xmm4	# e0c = rho0 * e0_total
	# rho0 is in xmm0

	# Load s values (we don't read internal energy, so first 5)
	movsd	0(%rcx), %xmm5	# rho1
	movsd	8(%rcx), %xmm6	# u1
	movsd	16(%rcx), %xmm7	# v1
	movsd	24(%rcx), %xmm8	# w1
	movsd	32(%rcx), %xmm9	# e1_total

	# Compute conserved values for s
	mulsd	%xmm5, %xmm6	# px1 = rho1 * u1
	mulsd	%xmm5, %xmm7	# py1 = rho1 * v1
	mulsd	%xmm5, %xmm8	# pz1 = rho1 * w1
	mulsd	%xmm5, %xmm9	# e1c = rho1 * e1_total
	# rho1 is in xmm5

	# Compute new mass
	# mass = c1*rho0 + c2*rho1 - factor*(flux_right_mass - flux_left_mass)
	movsd	0(%r8), %xmm10	# flux_left_mass
	movsd	0(%r9), %xmm11	# flux_right_mass
	subsd	%xmm10, %xmm11	# diff = right - left
	mulsd	%xmm16, %xmm11	# factor * diff

	mulsd	%xmm17, %xmm0	# c1 * rho0
	mulsd	%xmm18, %xmm5	# c2 * rho1
	addsd	%xmm5, %xmm0	# c1*rho0 + c2*rho1
	subsd	%xmm11, %xmm0	# mass

	# Clamp mass
	comisd	%xmm19, %xmm0
	jnl	.Lmass_ok
	movapd	%xmm19, %xmm0
.Lmass_ok:
	# xmm0 = new_rho

	# Compute new x-momentum
	movsd	8(%r8), %xmm10	# flux_left_px
	movsd	8(%r9), %xmm11	# flux_right_px
	subsd	%xmm10, %xmm11	# diff
	mulsd	%xmm16, %xmm11	# factor * diff

	mulsd	%xmm17, %xmm1	# c1 * px0
	mulsd	%xmm18, %xmm6	# c2 * px1
	addsd	%xmm6, %xmm1	# sum
	subsd	%xmm11, %xmm1	# px_new

	# Compute new y-momentum
	movsd	16(%r8), %xmm10	# flux_left_py
	movsd	16(%r9), %xmm11	# flux_right_py
	subsd	%xmm10, %xmm11	# diff
	mulsd	%xmm16, %xmm11	# factor * diff

	mulsd	%xmm17, %xmm2	# c1 * py0
	mulsd	%xmm18, %xmm7	# c2 * py1
	addsd	%xmm7, %xmm2	# sum
	subsd	%xmm11, %xmm2	# py_new

	# Compute new z-momentum
	movsd	24(%r8), %xmm10	# flux_left_pz
	movsd	24(%r9), %xmm11	# flux_right_pz
	subsd	%xmm10, %xmm11	# diff
	mulsd	%xmm16, %xmm11	# factor * diff

	mulsd	%xmm17, %xmm3	# c1 * pz0
	mulsd	%xmm18, %xmm8	# c2 * pz1
	addsd	%xmm8, %xmm3	# sum
	subsd	%xmm11, %xmm3	# pz_new

	# Compute new energy
	movsd	32(%r8), %xmm10	# flux_left_e
	movsd	32(%r9), %xmm11	# flux_right_e
	subsd	%xmm10, %xmm11	# diff
	mulsd	%xmm16, %xmm11	# factor * diff

	mulsd	%xmm17, %xmm4	# c1 * e0c
	mulsd	%xmm18, %xmm9	# c2 * e1c
	addsd	%xmm9, %xmm4	# sum
	subsd	%xmm11, %xmm4	# e_new

	# Compute velocities
	divsd	%xmm0, %xmm1	# u = px/rho
	divsd	%xmm0, %xmm2	# v = py/rho
	divsd	%xmm0, %xmm3	# w = pz/rho

	# Compute total energy per mass
	divsd	%xmm0, %xmm4	# e_total_mass

	# Clamp e_total_mass
	comisd	%xmm20, %xmm4
	jnl	.Le_ok
	movapd	%xmm20, %xmm4
.Le_ok:
	# xmm4 = e_total_mass_clamped

	# Store e_total_mass to s[6*i+4]
	movsd	%xmm4, 32(%rcx)

	# Compute kinetic energy = 0.5*(u^2+v^2+w^2)
	mulsd	%xmm1, %xmm10	# u^2
	mulsd	%xmm2, %xmm11	# v^2
	addsd	%xmm11, %xmm10	# u^2 + v^2
	mulsd	%xmm3, %xmm12	# w^2
	addsd	%xmm12, %xmm10	# sum of squares

	# Divide by 2
	movsd	$0x3FE0000000000000, %xmm13	# 0.5
	mulsd	%xmm13, %xmm10	# ke = 0.5 * sum

	# e_int = e_total_mass - ke
	movapd	%xmm4, %xmm14	# save e_total_mass_clamped
	subsd	%xmm10, %xmm14	# e_int = e_total_mass - ke

	# Clamp e_int
	comisd	%xmm20, %xmm14
	jnl	.Leint_ok
	movapd	%xmm20, %xmm14
.Leint_ok:
	# Store e_int to s[6*i+5]
	movsd	%xmm14, 40(%rcx)

	# Store rho, u, v, w to s[6*i]..s[6*i+3]
	movsd	%xmm0, 0(%rcx)
	movsd	%xmm1, 8(%rcx)
	movsd	%xmm2, 16(%rcx)
	movsd	%xmm3, 24(%rcx)

	addq	$1, %rbx
	jmp	.Lloop_start

.Lloop_end:
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_rkupdate, .-spark_rkupdate
