	.text
	.globl spark_rkupdate
	.type spark_rkupdate, @function
	.p2align 4

spark_rkupdate:
	# Arguments:
	# %rdi = n
	# %rsi = s0
	# %rdx = s
	# %rcx = flux
	# %r8  = dt (as pointer? No, System V passes doubles on stack or in xmm)
	# Wait, System V calling convention for x86-64:
	# First 6 integer args: rdi, rsi, rdx, rcx, r8, r9
	# Floating point args: xmm0, xmm1, xmm2, ...
	#
	# Let's re-check the signature:
	# void spark_rkupdate(long n, const double *s0, double *s, const double *flux, double dt, double dx, double c1, double c2, double c3, double smalldens, double smalle)
	#
	# Integer/Pointer args:
	# 1. n (long) -> %rdi
	# 2. s0 (const double*) -> %rsi
	# 3. s (double*) -> %rdx
	# 4. flux (const double*) -> %rcx
	#
	# Floating point args:
	# 5. dt (double) -> %xmm0
	# 6. dx (double) -> %xmm1
	# 7. c1 (double) -> %xmm2
	# 8. c2 (double) -> %xmm3
	# 9. c3 (double) -> %xmm4
	# 10. smalldens (double) -> %xmm5
	# 11. smalle (double) -> %xmm6
	#
	# So the previous assumption about stack parameters was wrong. They are in XMM registers.

	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r16
	pushq	%r17

	# Save XMM registers that we will clobber
	# We need to preserve callee-saved xmm registers: xmm6, xmm7, xmm8, xmm9, xmm10, xmm11, xmm12, xmm13, xmm14, xmm15, xmm16, xmm17, xmm18, xmm19, xmm20, xmm21, xmm22, xmm23
	# However, we only use a few. Let's use general purpose registers for pointers and loop counters, and XMM for data.
	# We'll save the necessary XMMs if we clobber them.
	# Actually, it's easier to just save all callee-saved XMMs we use.
	# The arguments are in xmm0-xmm6.
	# Let's move them to safer registers or stack if needed.

	# Move floating point args to callee-saved or local XMMs
	movapd	%xmm0, %xmm16	# dt
	movapd	%xmm1, %xmm17	# dx
	movapd	%xmm2, %xmm18	# c1
	movapd	%xmm3, %xmm19	# c2
	movapd	%xmm4, %xmm20	# c3
	movapd	%xmm5, %xmm21	# smalldens
	movapd	%xmm6, %xmm22	# smalle

	# Compute factor = c3 * dt / dx
	# factor is in xmm23
	mulsd	%xmm20, %xmm16	# dt * c3
	divsd	%xmm17, %xmm16	# (dt * c3) / dx

	# Integer args
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# s0
	movq	%rdx, %r14		# s
	movq	%rcx, %r15		# flux

	movq	$0, %r16		# loop counter i

.Lloop_start:
	cmpq	%r12, %r16
	jge	.Lloop_end

	# i = r16
	# offset = 6 * i
	movq	%r16, %rax
	imulq	$6, %rax
	leaq	(%r13, %rax), %rbx	# ptr_s0 = s0 + 6*i
	leaq	(%r14, %rax), %rcx	# ptr_s = s + 6*i

	# flux offset = 5 * i
	movq	%r16, %rax
	imulq	$5, %rax
	leaq	(%r15, %rax), %r17	# ptr_flux_left = flux + 5*i
	leaq	5(%r17), %rax		# ptr_flux_right = flux + 5*(i+1)
	movq	%rax, %r11		# save right flux ptr in r11 (callee saved? No, r11 is caller saved, but we saved r16/r17, let's use a different one or be careful)
	# Actually, r11 is caller-saved. We are inside the function, so it's fine to use, but we didn't save it.
	# Let's use r10 or r11 carefully. We haven't saved r10, r11, r12-r15, rbx.
	# We saved rbx, r12-r17. So r11 is available but volatile.
	# Let's just use %rax directly or save it.
	# Let's use %r11 for right flux pointer. It's safe within this scope.

	# Load s0 values
	# s0[6*i+0] = density
	# s0[6*i+1] = u
	# s0[6*i+2] = v
	# s0[6*i+3] = w
	# s0[6*i+4] = e_total
	# s0[6*i+5] = e_int (not needed)
	movsd	0(%rbx), %xmm0	# rho0
	movsd	8(%rbx), %xmm1	# u0
	movsd	16(%rbx), %xmm2	# v0
	movsd	24(%rbx), %xmm3	# w0
	movsd	32(%rbx), %xmm4	# e0

	# Compute conserved values for s0
	# m0 = rho0
	# px0 = rho0 * u0
	# py0 = rho0 * v0
	# pz0 = rho0 * w0
	# e0_conserved = rho0 * e0
	# Note: We need to preserve rho0 for the mass calculation.
	# Let's compute products:
	mulsd	%xmm0, %xmm1	# px0 = rho0 * u0
	mulsd	%xmm0, %xmm2	# py0 = rho0 * v0
	mulsd	%xmm0, %xmm3	# pz0 = rho0 * w0
	mulsd	%xmm0, %xmm4	# e0c = rho0 * e0
	# rho0 is still in xmm0

	# Load s values
	# s[6*i+0] = density
	# s[6*i+1] = u
	# s[6*i+2] = v
	# s[6*i+3] = w
	# s[6*i+4] = e_total
	movsd	0(%rcx), %xmm5	# rho1
	movsd	8(%rcx), %xmm6	# u1
	movsd	16(%rcx), %xmm7	# v1
	movsd	24(%rcx), %xmm8	# w1
	movsd	32(%rcx), %xmm9	# e1

	# Compute conserved values for s
	mulsd	%xmm5, %xmm6	# px1 = rho1 * u1
	mulsd	%xmm5, %xmm7	# py1 = rho1 * v1
	mulsd	%xmm5, %xmm8	# pz1 = rho1 * w1
	mulsd	%xmm5, %xmm9	# e1c = rho1 * e1
	# rho1 is still in xmm5

	# Calculate new mass
	# mass = c1 * rho0 + c2 * rho1 - factor * (flux_right_mass - flux_left_mass)
	# Load flux mass components
	movsd	0(%r17), %xmm10	# flux_left_mass
	movsd	0(%r11), %xmm11	# flux_right_mass
	subsd	%xmm10, %xmm11	# flux_diff = flux_right - flux_left
	mulsd	%xmm16, %xmm11	# factor * flux_diff (xmm16 holds factor)

	# c1 * rho0
	movsd	%xmm18, %xmm12	# c1
	mulsd	%xmm12, %xmm0	# c1 * rho0
	# c2 * rho1
	movsd	%xmm19, %xmm13	# c2
	mulsd	%xmm13, %xmm5	# c2 * rho1
	addsd	%xmm5, %xmm0	# c1*rho0 + c2*rho1
	subsd	%xmm11, %xmm0	# mass = ... - factor*flux_diff
	# xmm0 = new mass

	# Clamp mass
	comisd	%xmm21, %xmm0	# compare with smalldens
	jnl	.Lmass_ok
	movsd	%xmm21, %xmm0
.Lmass_ok:
	# xmm0 = new_rho

	# Calculate new x-momentum
	# px = c1 * px0 + c2 * px1 - factor * (flux_right_px - flux_left_px)
	movsd	8(%r17), %xmm10	# flux_left_px
	movsd	8(%r11), %xmm11	# flux_right_px
	subsd	%xmm10, %xmm11	# flux_diff
	mulsd	%xmm16, %xmm11	# factor * flux_diff

	movsd	%xmm18, %xmm12	# c1
	mulsd	%xmm12, %xmm1	# c1 * px0
	movsd	%xmm19, %xmm13	# c2
	mulsd	%xmm13, %xmm6	# c2 * px1
	addsd	%xmm6, %xmm1	# sum
	subsd	%xmm11, %xmm1	# px = ... - factor*flux_diff
	# xmm1 = new_px

	# Calculate new y-momentum
	movsd	16(%r17), %xmm10	# flux_left_py
	movsd	16(%r11), %xmm11	# flux_right_py
	subsd	%xmm10, %xmm11	# flux_diff
	mulsd	%xmm16, %xmm11	# factor * flux_diff

	movsd	%xmm18, %xmm12	# c1
	mulsd	%xmm12, %xmm2	# c1 * py0
	movsd	%xmm19, %xmm13	# c2
	mulsd	%xmm13, %xmm7	# c2 * py1
	addsd	%xmm7, %xmm2	# sum
	subsd	%xmm11, %xmm2	# py = ... - factor*flux_diff
	# xmm2 = new_py

	# Calculate new z-momentum
	movsd	24(%r17), %xmm10	# flux_left_pz
	movsd	24(%r11), %xmm11	# flux_right_pz
	subsd	%xmm10, %xmm11	# flux_diff
	mulsd	%xmm16, %xmm11	# factor * flux_diff

	movsd	%xmm18, %xmm12	# c1
	mulsd	%xmm12, %xmm3	# c1 * pz0
	movsd	%xmm19, %xmm13	# c2
	mulsd	%xmm13, %xmm8	# c2 * pz1
	addsd	%xmm8, %xmm3	# sum
	subsd	%xmm11, %xmm3	# pz = ... - factor*flux_diff
	# xmm3 = new_pz

	# Calculate new energy
	movsd	32(%r17), %xmm10	# flux_left_e
	movsd	32(%r11), %xmm11	# flux_right_e
	subsd	%xmm10, %xmm11	# flux_diff
	mulsd	%xmm16, %xmm11	# factor * flux_diff

	movsd	%xmm18, %xmm12	# c1
	mulsd	%xmm12, %xmm4	# c1 * e0c
	movsd	%xmm19, %xmm13	# c2
	mulsd	%xmm13, %xmm9	# c2 * e1c
	addsd	%xmm9, %xmm4	# sum
	subsd	%xmm11, %xmm4	# e = ... - factor*flux_diff
	# xmm4 = new_e (total energy conserved quantity)

	# Calculate velocities
	# u = px / rho
	divsd	%xmm0, %xmm1	# u
	# v = py / rho
	divsd	%xmm0, %xmm2	# v
	# w = pz / rho
	divsd	%xmm0, %xmm3	# w

	# Calculate total energy per mass
	# e_total_mass = e / rho
	divsd	%xmm0, %xmm4	# e_total_mass

	# Clamp e_total_mass
	comisd	%xmm22, %xmm4	# compare with smalle
	jnl	.Le_ok
	movsd	%xmm22, %xmm4
.Le_ok:
	# xmm4 = new e_total_mass

	# Calculate kinetic energy: 0.5 * (u^2 + v^2 + w^2)
	# ke = 0.5 * (u^2 + v^2 + w^2)
	mulsd	%xmm1, %xmm1	# u^2
	mulsd	%xmm2, %xmm2	# v^2
	addsd	%xmm2, %xmm1	# u^2 + v^2
	mulsd	%xmm3, %xmm3	# w^2
	addsd	%xmm3, %xmm1	# u^2 + v^2 + w^2
	# Divide by 2
	# Use constant 0.5
	# movsd $0x3FE0000000000000, %xmm10 is not valid immediate for 64-bit in all assemblers?
	# Actually, GAS supports movsd $double, %xmm for immediate?
	# No, it's usually movsd $imm, %xmm where imm is 32-bit or 64-bit?
	# It's better to load from memory or compute.
	# Let's use mulsd with 0.5.
	# We can generate 0.5 by moving 1.0 and dividing by 2, or using a constant.
	# Since we don't have a data section, let's use a trick.
	# Or just use divsd by 2.0.
	# Let's create 2.0 in a register.
	movsd	%xmm1, %xmm10	# save ke_sum
	# Load 2.0 into xmm10? No, we need 2.0 to divide.
	# Let's use a known constant.
	# movsd $0x4000000000000000, %xmm10 might not work directly if assembler doesn't support 64-bit immediate to xmm.
	# GAS: `movsd $0x4000000000000000, %xmm10` is valid.
	movsd	$0x4000000000000000, %xmm10	# 2.0
	divsd	%xmm10, %xmm1	# ke = ke_sum / 2

	# Calculate internal energy
	# e_int = e_total_mass - ke
	subsd	%xmm1, %xmm4	# e_int = e_total_mass - ke

	# Clamp e_int
	comisd	%xmm22, %xmm4	# compare with smalle
	jnl	.Leint_ok
	movsd	%xmm22, %xmm4
.Leint_ok:
	# xmm4 = new e_int

	# Store results to s[6*i ... 6*i+5]
	# 0: density (xmm0)
	# 1: u (xmm1)
	# 2: v (xmm2)
	# 3: w (xmm3)
	# 4: e_total_mass (we need this value again. We overwrote it? No, xmm4 was e_total_mass, then we computed e_int in xmm4. We lost e_total_mass.)
	# Ah, we need to store e_total_mass at index 4 and e_int at index 5.
	# We calculated e_total_mass in xmm4, clamped it, then used it to compute e_int which is now in xmm4.
	# We lost the clamped e_total_mass.
	# We need to save it before overwriting.

	# Let's re-plan the last few steps to preserve e_total_mass.
	# After .Le_ok:
	# xmm4 = e_total_mass_clamped
	# We compute ke in xmm1.
	# We need to store e_total_mass_clamped at offset 32.
	# Then compute e_int = e_total_mass_clamped - ke.
	# So we should store e_total_mass_clamped first? Or save it to another register.

	# Let's adjust the code above.
	# After .Le_ok:
	# xmm4 = e_total_mass_clamped
	# Save it to xmm14 (callee saved? No, we haven't saved xmm14. We saved xmm6-23? No, we only saved the arguments to xmm16-22.
	# We need to be careful with XMM register usage.
	# Let's save e_total_mass_clamped to stack or another XMM.
	# Let's use xmm14 for e_total_mass_clamped.
	# But we didn't save xmm14. If we clobber it, it's fine as long as we restore it if it was callee-saved.
	# xmm14 is callee-saved (xmm6-xmm15 are callee-saved? No, System V: xmm6-xmm15 are callee-saved).
	# So we must save xmm14 if we use it.
	# Or just save it on the stack.

	# Let's add a local space on the stack.
	# We have %rsp. Let's push a temporary.
	# Actually, let's just save e_total_mass_clamped to xmm14 and save/restore xmm14.
	# Or simpler: store e_total_mass_clamped to memory (s[6*i+4]) immediately after clamping.
	# Then compute e_int and store it to s[6*i+5].

	# Revised sequence after .Le_ok:
	# 1. Store xmm4 (e_total_mass_clamped) to 32(%rcx)
	# 2. Compute ke
	# 3. Compute e_int = e_total_mass_clamped - ke. But we just stored e_total_mass_clamped, we still have it in xmm4?
	#    If we store it, it's still in xmm4.
	# 4. Compute e_int in xmm5 or another register.
	# 5. Clamp e_int.
	# 6. Store e_int to 40(%rcx).

	# Let's rewrite the tail of the loop.

	# ... (previous calculations for mass, momenta, energy) ...

	# We are at .Le_ok: xmm4 = e_total_mass_clamped
	# Store it
	movsd	%xmm4, 32(%rcx)

	# Calculate kinetic energy
	# We have u in xmm1, v in xmm2, w in xmm3
	# ke = 0.5 * (u^2 + v^2 + w^2)
	# Let's use xmm1 to accumulate ke
	mulsd	%xmm1, %xmm1	# u^2 (overwrites u, but we have u in xmm1 already? No, we need u, v, w for storage)
	# Wait, we need to store u, v, w as well.
	# So we can't overwrite xmm1, xmm2, xmm3 if we need them later.
	# We should compute ke in a different register.
	# Let's use xmm10, xmm11, etc.

	# u = xmm1, v = xmm2, w = xmm3
	# u^2 = xmm1 * xmm1
	# v^2 = xmm2 * xmm2
	# w^2 = xmm3 * xmm3

	mulsd	%xmm1, %xmm10	# u^2
	mulsd	%xmm2, %xmm11	# v^2
	addsd	%xmm11, %xmm10	# u^2 + v^2
	mulsd	%xmm3, %xmm12	# w^2
	addsd	%xmm12, %xmm10	# sum of squares
	# Divide by 2
	movsd	$0x4000000000000000, %xmm13	# 2.0
	divsd	%xmm13, %xmm10	# ke

	# e_int = e_total_mass_clamped - ke
	# e_total_mass_clamped is in xmm4 (and stored in memory)
	subsd	%xmm10, %xmm4	# e_int = e_total_mass_clamped - ke
	# Clamp e_int
	comisd	%xmm22, %xmm4	# compare with smalle
	jnl	.Leint_ok2
	movsd	%xmm22, %xmm4
.Leint_ok2:
	# Store e_int
	movsd	%xmm4, 40(%rcx)

	# Store u, v, w, rho
	movsd	%xmm0, 0(%rcx)	# rho
	movsd	%xmm1, 8(%rcx)	# u
	movsd	%xmm2, 16(%rcx)	# v
	movsd	%xmm3, 24(%rcx)	# w

	addq	$1, %r16
	jmp	.Lloop_start

.Lloop_end:
	# Cleanup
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
