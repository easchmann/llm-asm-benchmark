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
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11

	# Map arguments to safe registers
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# s0
	movq	%rdx, %r14		# s
	movq	%rcx, %r15		# flux

	# Compute factor = c3 * dt / dx
	# dt is in xmm0, c3 in xmm4, dx in xmm1
	movsd	%xmm4, %xmm16		# xmm16 = c3
	mulsd	%xmm0, %xmm16		# xmm16 = c3 * dt
	divsd	%xmm1, %xmm16		# xmm16 = c3 * dt / dx

	movsd	%xmm2, %xmm17		# c1
	movsd	%xmm3, %xmm18		# c2
	movsd	%xmm5, %xmm19		# smalldens
	movsd	%xmm6, %xmm20		# smalle

	movq	$0, %rbx		# i = 0

.Lloop_start:
	cmpq	%r12, %rbx
	jge	.Lloop_end

	# Compute offsets: cell data is 6*i
	movq	%rbx, %r8
	imulq	$6, %r8
	leaq	(%r13, %r8), %r9		# s0_ptr
	leaq	(%r14, %r8), %r10		# s_ptr

	# Flux pointers: face i is at flux + 5*i, face i+1 at flux + 5*(i+1)
	movq	%rbx, %r11
	imulq	$5, %r11
	leaq	(%r15, %r11), %rax	# flux_left_ptr
	leaq	5(%rax), %rdi		# flux_right_ptr

	# Load s0 values
	movsd	0(%r9), %xmm0		# rho0
	movsd	8(%r9), %xmm1		# u0
	movsd	16(%r9), %xmm2		# v0
	movsd	24(%r9), %xmm3		# w0
	movsd	32(%r9), %xmm4		# e0_total

	# Compute conserved values for s0
	mulsd	%xmm0, %xmm1		# px0 = rho0 * u0
	mulsd	%xmm0, %xmm2		# py0 = rho0 * v0
	mulsd	%xmm0, %xmm3		# pz0 = rho0 * w0
	mulsd	%xmm0, %xmm4		# e0c = rho0 * e0_total
	# rho0 is in xmm0

	# Load s values (first 5, we don't need internal energy)
	movsd	0(%r10), %xmm5		# rho1
	movsd	8(%r10), %xmm6		# u1
	movsd	16(%r10), %xmm7		# v1
	movsd	24(%r10), %xmm8		# w1
	movsd	32(%r10), %xmm9		# e1_total

	# Compute conserved values for s
	mulsd	%xmm5, %xmm6		# px1 = rho1 * u1
	mulsd	%xmm5, %xmm7		# py1 = rho1 * v1
	mulsd	%xmm5, %xmm8		# pz1 = rho1 * w1
	mulsd	%xmm5, %xmm9		# e1c = rho1 * e1_total
	# rho1 is in xmm5

	# Compute new mass
	# mass = c1*rho0 + c2*rho1 - factor*(flux_right_mass - flux_left_mass)
	movsd	0(%rax), %xmm10		# flux_left_mass
	movsd	0(%rdi), %xmm11		# flux_right_mass
	subsd	%xmm10, %xmm11		# diff = right - left
	mulsd	%xmm16, %xmm11		# factor * diff

	mulsd	%xmm17, %xmm0		# c1 * rho0
	mulsd	%xmm18, %xmm5		# c2 * rho1
	addsd	%xmm5, %xmm0		# c1*rho0 + c2*rho1
	subsd	%xmm11, %xmm0		# mass

	# Clamp mass
	comisd	%xmm19, %xmm0
	jnl	.Lmass_ok
	movsd	%xmm19, %xmm0
.Lmass_ok:
	# xmm0 = new_rho

	# Compute new x-momentum
	movsd	8(%rax), %xmm10		# flux_left_px
	movsd	8(%rdi), %xmm11		# flux_right_px
	subsd	%xmm10, %xmm11		# diff
	mulsd	%xmm16, %xmm11		# factor * diff

	mulsd	%xmm17, %xmm1		# c1 * px0
	mulsd	%xmm18, %xmm6		# c2 * px1
	addsd	%xmm6, %xmm1		# sum
	subsd	%xmm11, %xmm1		# px_new

	# Compute new y-momentum
	movsd	16(%rax), %xmm10		# flux_left_py
	movsd	16(%rdi), %xmm11		# flux_right_py
	subsd	%xmm10, %xmm11		# diff
	mulsd	%xmm16, %xmm11		# factor * diff

	mulsd	%xmm17, %xmm2		# c1 * py0
	mulsd	%xmm18, %xmm7		# c2 * py1
	addsd	%xmm7, %xmm2		# sum
	subsd	%xmm11, %xmm2		# py_new

	# Compute new z-momentum
	movsd	24(%rax), %xmm10		# flux_left_pz
	movsd	24(%rdi), %xmm11		# flux_right_pz
	subsd	%xmm10, %xmm11		# diff
	mulsd	%xmm16, %xmm11		# factor * diff

	mulsd	%xmm17, %xmm3		# c1 * pz0
	mulsd	%xmm18, %xmm8		# c2 * pz1
	addsd	%xmm8, %xmm3		# sum
	subsd	%xmm11, %xmm3		# pz_new

	# Compute new energy
	movsd	32(%rax), %xmm10		# flux_left_e
	movsd	32(%rdi), %xmm11		# flux_right_e
	subsd	%xmm10, %xmm11		# diff
	mulsd	%xmm16, %xmm11		# factor * diff

	mulsd	%xmm17, %xmm4		# c1 * e0c
	mulsd	%xmm18, %xmm9		# c2 * e1c
	addsd	%xmm9, %xmm4		# sum
	subsd	%xmm11, %xmm4		# e_new

	# Compute velocities
	divsd	%xmm0, %xmm1		# u = px/rho
	divsd	%xmm0, %xmm2		# v = py/rho
	divsd	%xmm0, %xmm3		# w = pz/rho

	# Compute total energy per mass
	divsd	%xmm0, %xmm4		# e_total_mass

	# Clamp e_total_mass
	comisd	%xmm20, %xmm4
	jnl	.Le_ok
	movsd	%xmm20, %xmm4
.Le_ok:
	# xmm4 = e_total_mass_clamped

	# Compute kinetic energy = 0.5*(u^2+v^2+w^2)
	mulsd	%xmm1, %xmm10		# u^2
	mulsd	%xmm2, %xmm11		# v^2
	addsd	%xmm11, %xmm10		# u^2 + v^2
	mulsd	%xmm3, %xmm12		# w^2
	addsd	%xmm12, %xmm10		# sum of squares

	# Multiply by 0.5
	movsd	$0x3FE0000000000000, %xmm13
	mulsd	%xmm13, %xmm10		# ke = 0.5 * sum

	# e_int = e_total_mass - ke
	movsd	%xmm4, %xmm14		# save e_total_mass_clamped
	subsd	%xmm10, %xmm14		# e_int = e_total_mass - ke

	# Clamp e_int
	comisd	%xmm20, %xmm14
	jnl	.Leint_ok
	movsd	%xmm20, %xmm14
.Leint_ok:

	# Store all 6 values to s
	movsd	%xmm0, 0(%r10)		# density
	movsd	%xmm1, 8(%r10)		# u
	movsd	%xmm2, 16(%r10)		# v
	movsd	%xmm3, 24(%r10)		# w
	movsd	%xmm4, 32(%r10)		# e_total
	movsd	%xmm14, 40(%r10)		# e_int

	addq	$1, %rbx
	jmp	.Lloop_start

.Lloop_end:
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_rkupdate, .-spark_rkupdate
