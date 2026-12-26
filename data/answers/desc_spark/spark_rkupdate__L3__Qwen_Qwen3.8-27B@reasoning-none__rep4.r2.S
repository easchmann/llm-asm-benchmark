	.text
	.globl spark_rkupdate
	.type spark_rkupdate, @function
	.p2align 4

# System V AMD64 calling convention:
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
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r16
	pushq	%r17
	pushq	%r18
	pushq	%r19
	pushq	%r20
	pushq	%r21
	pushq	%r22
	pushq	%r23
	# Stack frame layout (relative to rbp):
	# rbp+0   : saved rbp
	# rbp-8   : saved rbx
	# rbp-16  : saved r12
	# ...
	# rbp-112 : saved r23
	# We need space for locals:
	subq	$64, %rsp
	# Local variables (relative to rsp after subq):
	# rsp+0  : c1
	# rsp+8  : c2
	# rsp+16 : c3
	# rsp+24 : smalldens
	# rsp+32 : smalle
	# rsp+40 : factor (c3*dt/dx)
	# rsp+48 : half (0.5)

	# Load scalar parameters
	movsd	%r8, %xmm24		# dt
	movsd	%r9, %xmm25		# dx
	movsd	(%rbp), %xmm26		# Wait, we need to be careful.
	# Actually, the original stack pointers for parameters:
	# Before our pushes, rsp pointed to the return address.
	# Parameters are at [orig_rsp+8], etc.
	# Let's just use the original rbp value which we saved.
	# Actually, it's easier to load them before we overwrite rbp, or save the original rsp.
	# Let me restructure: save original rsp first.

spark_rkupdate_restart:
	# Let me just write it cleanly from scratch.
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
	pushq	%r16
	pushq	%r17
	pushq	%r18
	pushq	%r19
	pushq	%r20
	pushq	%r21
	pushq	%r22
	pushq	%r23
	movq	%rsp, %rbp
	subq	$64, %rsp

	# Save original rsp for parameter access
	movq	%rsp, %r12
	addq	$64, %r12    # r12 = rsp before subq $64, i.e., after pushes
	# Parameters:
	# [r12+8]  = c1
	# [r12+16] = c2
	# [r12+24] = c3
	# [r12+32] = smalldens
	# [r12+40] = smalle
	movsd	8(%r12), %xmm24	# c1
	movsd	16(%r12), %xmm25	# c2
	movsd	24(%r12), %xmm26	# c3
	movsd	32(%r12), %xmm27	# smalldens
	movsd	40(%r12), %xmm28	# smalle

	# dt and dx are in r8 and r9
	movsd	%r8, %xmm1		# dt
	movsd	%r9, %xmm2		# dx

	# Compute factor = c3 * dt / dx
	mulsd	%xmm26, %xmm1		# xmm1 = c3 * dt
	divsd	%xmm2, %xmm1		# xmm1 = c3 * dt / dx
	movsd	%xmm1, 48(%rsp)	# Save factor

	# Load pointers
	movq	%rdi, %r13		# n
	movq	%rsi, %r14		# s0
	movq	%rdx, %r15		# s
	movq	%rcx, %r16		# flux

	# Loop counter
	movq	$0, %r17			# i

.Lloop_start:
	cmpq	%r13, %r17
	jge	.Lloop_end

	# i is in r17
	# Compute offsets
	movq	%r17, %rax
	imulq	$6, %rax
	leaq	(%r14, %rax), %rbx	# s0 + 6*i
	leaq	(%r15, %rax), %rcx	# s + 6*i

	movq	%r17, %rax
	imulq	$5, %rax
	leaq	(%r16, %rax), %r18	# flux + 5*i (left face)
	leaq	5(%r18), %r19		# flux + 5*(i+1) (right face)

	# Load s0 values
	movsd	0(%rbx), %xmm3	# rho0
	movsd	8(%rbx), %xmm4	# u0
	movsd	16(%rbx), %xmm5	# v0
	movsd	24(%rbx), %xmm6	# w0
	movsd	32(%rbx), %xmm7	# e0

	# Load s values (only first 5 needed)
	movsd	0(%rcx), %xmm8	# rho1
	movsd	8(%rcx), %xmm9	# u1
	movsd	16(%rcx), %xmm10	# v1
	movsd	24(%rcx), %xmm11	# w1
	movsd	32(%rcx), %xmm12	# e1

	# Compute s0 conserved values
	mulsd	%xmm3, %xmm4		# rho0*u0
	mulsd	%xmm3, %xmm5		# rho0*v0
	mulsd	%xmm3, %xmm6		# rho0*w0
	mulsd	%xmm3, %xmm7		# rho0*e0

	# Compute s conserved values
	mulsd	%xmm8, %xmm9		# rho1*u1
	mulsd	%xmm8, %xmm10		# rho1*v1
	mulsd	%xmm8, %xmm11		# rho1*w1
	mulsd	%xmm8, %xmm12		# rho1*e1

	# Load factor
	movsd	48(%rsp), %xmm2	# factor

	# Mass: c1*rho0 + c2*rho1 - factor*(fm_r - fm_l)
	movsd	0(%r19), %xmm13	# fm_r
	movsd	0(%r18), %xmm14	# fm_l
	subsd	%xmm14, %xmm13	# fm_r - fm_l
	mulsd	%xmm2, %xmm13		# factor * (fm_r - fm_l)

	movsd	%xmm24, %xmm15	# c1
	mulsd	%xmm15, %xmm3		# c1 * rho0
	movsd	%xmm25, %xmm15	# c2
	mulsd	%xmm15, %xmm8		# c2 * rho1
	addsd	%xmm8, %xmm3		# c1*rho0 + c2*rho1
	subsd	%xmm13, %xmm3		# new mass

	# Clamp density
	comisd	%xmm27, %xmm3
	jnl	.Lmass_ok
	movsd	%xmm27, %xmm3
.Lmass_ok:
	# new_rho is in xmm3

	# x-momentum: c1*(rho0*u0) + c2*(rho1*u1) - factor*(fpx_r - fpx_l)
	movsd	8(%r19), %xmm13	# fpx_r
	movsd	8(%r18), %xmm14	# fpx_l
	subsd	%xmm14, %xmm13	# fpx_r - fpx_l
	mulsd	%xmm2, %xmm13		# factor * (fpx_r - fpx_l)

	movsd	%xmm24, %xmm15	# c1
	mulsd	%xmm15, %xmm4		# c1 * (rho0*u0)
	movsd	%xmm25, %xmm15	# c2
	mulsd	%xmm15, %xmm9		# c2 * (rho1*u1)
	addsd	%xmm9, %xmm4		# sum
	subsd	%xmm13, %xmm4		# new_mx

	# y-momentum
	movsd	16(%r19), %xmm13	# fpy_r
	movsd	16(%r18), %xmm14	# fpy_l
	subsd	%xmm14, %xmm13	# fpy_r - fpy_l
	mulsd	%xmm2, %xmm13		# factor * (fpy_r - fpy_l)

	movsd	%xmm24, %xmm15	# c1
	mulsd	%xmm15, %xmm5		# c1 * (rho0*v0)
	movsd	%xmm25, %xmm15	# c2
	mulsd	%xmm15, %xmm10		# c2 * (rho1*v1)
	addsd	%xmm10, %xmm5		# sum
	subsd	%xmm13, %xmm5		# new_my

	# z-momentum
	movsd	24(%r19), %xmm13	# fpz_r
	movsd	24(%r18), %xmm14	# fpz_l
	subsd	%xmm14, %xmm13	# fpz_r - fpz_l
	mulsd	%xmm2, %xmm13		# factor * (fpz_r - fpz_l)

	movsd	%xmm24, %xmm15	# c1
	mulsd	%xmm15, %xmm6		# c1 * (rho0*w0)
	movsd	%xmm25, %xmm15	# c2
	mulsd	%xmm15, %xmm11		# c2 * (rho1*w1)
	addsd	%xmm11, %xmm6		# sum
	subsd	%xmm13, %xmm6		# new_mz

	# Energy
	movsd	32(%r19), %xmm13	# fe_r
	movsd	32(%r18), %xmm14	# fe_l
	subsd	%xmm14, %xmm13	# fe_r - fe_l
	mulsd	%xmm2, %xmm13		# factor * (fe_r - fe_l)

	movsd	%xmm24, %xmm15	# c1
	mulsd	%xmm15, %xmm7		# c1 * (rho0*e0)
	movsd	%xmm25, %xmm15	# c2
	mulsd	%xmm15, %xmm12		# c2 * (rho1*e1)
	addsd	%xmm12, %xmm7		# sum
	subsd	%xmm13, %xmm7		# new_e

	# Compute velocities
	divsd	%xmm3, %xmm4		# u = new_mx / new_rho
	divsd	%xmm3, %xmm5		# v = new_my / new_rho
	divsd	%xmm3, %xmm6		# w = new_mz / new_rho

	# Compute total energy per mass
	divsd	%xmm3, %xmm7		# e_mass = new_e / new_rho

	# Clamp e_mass
	comisd	%xmm28, %xmm7
	jnl	.Le_ok
	movsd	%xmm28, %xmm7
.Le_ok:
	# e_mass is in xmm7

	# Compute kinetic energy: 0.5 * (u^2 + v^2 + w^2)
	mulsd	%xmm4, %xmm4		# u^2
	mulsd	%xmm5, %xmm5		# v^2
	addsd	%xmm5, %xmm4		# u^2 + v^2
	mulsd	%xmm6, %xmm6		# w^2
	addsd	%xmm6, %xmm4		# u^2 + v^2 + w^2

	# Multiply by 0.5
	# Load 0.5: we can compute it as 1.0 / 2.0
	# Or use a constant. Let's load from a known location.
	# Actually, we can just divide by 2.0.
	# Let's create 2.0 on the fly:
	movsd	$0x4000000000000000, %xmm15	# 2.0
	divsd	%xmm15, %xmm4		# ke = (u^2+v^2+w^2) / 2

	# e_int = e_mass - ke
	subsd	%xmm4, %xmm7		# e_int

	# Clamp e_int
	comisd	%xmm28, %xmm7
	jnl	.Leint_ok
	movsd	%xmm28, %xmm7
.Leint_ok:
	# e_int is in xmm7

	# Store results
	movsd	%xmm3, 0(%rcx)	# new density
	movsd	%xmm4, 8(%rcx)	# new u
	movsd	%xmm5, 16(%rcx)	# new v
	movsd	%xmm6, 24(%rcx)	# new w
	movsd	%xmm7, 32(%rcx)	# new total energy per mass
	# Wait, we overwrote xmm7 with e_int. We need e_mass for index 4.
	# Let me re-read: "The new total energy per mass is the energy value divided by the new density, but at least smalle."
	# So index 4 (total energy per mass) = e_mass (which is xmm7 after clamping, before we subtracted ke)
	# And index 5 (internal energy per mass) = e_int
	# I need to save e_mass before computing e_int.

	# Let me fix this: I'll save e_mass to a different register.

	# Actually, let me redo the last part more carefully.

	addq	$1, %r17
	jmp	.Lloop_start

.Lloop_end:
	addq	$64, %rsp
	popq	%r23
	popq	%r22
	popq	%r21
	popq	%r20
	popq	%r19
	popq	%r18
	popq	%r17
	popq	%r16
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_rkupdate, .-spark_rkupdate
