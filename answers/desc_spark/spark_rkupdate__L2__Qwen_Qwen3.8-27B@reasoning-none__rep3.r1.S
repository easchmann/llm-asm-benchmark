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
#   stack: c1, c2, c3, smalldens, smalle
#
# We save callee-saved registers and set up a frame.

spark_rkupdate:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	# Allocate 32 bytes for temporaries (we'll use [rbp-32] area)
	subq	$32, %rsp
	movq	%rsp, %rbp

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

	movsd	%xmm10, [rbp+8]		# c1
	movsd	%xmm11, [rbp+16]		# c2
	movsd	%xmm12, [rbp+24]		# c3
	movsd	%xmm13, [rbp+32]		# smalldens
	movsd	%xmm14, [rbp+40]		# smalle

	# dt in %r8, dx in %r9
	movsd	%xmm0, %r8			# xmm0 = dt
	movsd	%xmm1, %r9			# xmm1 = dx

	# theta = c3 * dt
	vmulsd	%xmm12, %xmm12, %xmm0	# xmm12 = c3 * dt = theta

	# gamma = theta / dx
	vdivsd	%xmm12, %xmm12, %xmm1	# xmm12 = theta / dx

	# Precompute c1, c2 into broadcast-friendly form
	# We'll use scalar ops since we only need one double each.

L_loop:
	cmpq	$0, %r12
	jle	L_end

	# Process cell i (r13 = s0 + 48*i, r14 = s + 48*i, r15 = flux + 40*i)
	# Load from s0: rho0, vx0, vy0, vz0, q0 (indices 0,1,2,3,4)
	movsd	%xmm0, [r13]		# rho0
	movsd	%xmm1, [r13+8]		# vx0
	movsd	%xmm2, [r13+16]		# vy0
	movsd	%xmm3, [r13+24]		# vz0
	movsd	%xmm4, [r13+32]		# q0

	# U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0)
	vmulsd	%xmm5, %xmm0, %xmm1		# rho0*vx0
	vmulsd	%xmm6, %xmm0, %xmm2		# rho0*vy0
	vmulsd	%xmm7, %xmm0, %xmm3		# rho0*vz0
	vmulsd	%xmm8, %xmm0, %xmm4		# rho0*q0
	# xmm0=rho0, xmm5=rho0*vx0, xmm6=rho0*vy0, xmm7=rho0*vz0, xmm8=rho0*q0

	# Load from s: rho_s, vx_s, vy_s, vz_s, q_s
	movsd	%xmm9, [r14]		# rho_s
	movsd	%xmm10, [r14+8]		# vx_s
	movsd	%xmm11, [r14+16]		# vy_s
	movsd	%xmm12, [r14+24]		# vz_s
	movsd	%xmm13, [r14+32]		# q_s

	# Us = (rho_s, rho_s*vx_s, rho_s*vy_s, rho_s*vz_s, rho_s*q_s)
	vmulsd	%xmm14, %xmm9, %xmm10		# rho_s*vx_s
	vmulsd	%xmm15, %xmm9, %xmm11		# rho_s*vy_s
	vmulsd	%xmm0,  %xmm9, %xmm12		# rho_s*vz_s
	vmulsd	%xmm1,  %xmm9, %xmm13		# rho_s*q_s
	# Us: rho_s in xmm9, xmm14, xmm15, xmm0, xmm1

	# Spill U0 components to stack
	movsd	[r14-32+0],  %xmm0		# U0[0] = rho0  -- wait, r14 is s pointer, can't use it
	# Let's use the 32 bytes we allocated: [rbp-32] through [rbp-1]
	# That's 4 doubles. We need 5 for U0 and 5 for Us. Not enough.
	# Let's increase our frame.
	# Actually, let's just compute each U component directly without storing U0 and Us.
	# U[w] = c1*U0[w] + c2*Us[w] + gamma*(F-[w] - F+[w])
	
	# Reload needed values since we overwrote some xmm registers
	# Let me redo this more carefully.
	
	# Reload U0 components
	movsd	%xmm0, [r13]		# rho0
	movsd	%xmm1, [r13+8]		# vx0
	movsd	%xmm2, [r13+16]		# vy0
	movsd	%xmm3, [r13+24]		# vz0
	movsd	%xmm4, [r13+32]		# q0
	vmulsd	%xmm5, %xmm0, %xmm1		# U0[1] = rho0*vx0
	vmulsd	%xmm6, %xmm0, %xmm2		# U0[2] = rho0*vy0
	vmulsd	%xmm7, %xmm0, %xmm3		# U0[3] = rho0*vz0
	vmulsd	%xmm8, %xmm0, %xmm4		# U0[4] = rho0*q0

	# Reload Us components
	movsd	%xmm9, [r14]		# rho_s
	movsd	%xmm10, [r14+8]		# vx_s
	movsd	%xmm11, [r14+16]		# vy_s
	movsd	%xmm12, [r14+24]		# vz_s
	movsd	%xmm13, [r14+32]		# q_s
	vmulsd	%xmm14, %xmm9, %xmm10		# Us[1] = rho_s*vx_s
	vmulsd	%xmm15, %xmm9, %xmm11		# Us[2] = rho_s*vy_s
	vmulsd	%xmm0,  %xmm9, %xmm12		# Us[3] = rho_s*vz_s
	vmulsd	%xmm1,  %xmm9, %xmm13		# Us[4] = rho_s*q_s

	# Now compute each U[w] = c1*U0[w] + c2*Us[w] + gamma*(F-[w]-F+[w])
	# gamma is in xmm12

	# Component 0: mass
	# U0[0] = xmm0, Us[0] = xmm9
	vmulsd	%xmm2, %xmm0, %xmm14		# c1*U0[0] -- wait, xmm14 is Us[1], not c1!
	
	# I need to keep c1 and c2 in dedicated registers. Let me reload them.
	# c1 was in xmm10, c2 in xmm11, but I overwrote them.
	# Let me reload from stack.
	
	# Actually, let me restart with a cleaner approach.
	# Reload c1, c2, c3, smalldens, smalle
	movsd	%xmm10, [rbp+8]		# c1
	movsd	%xmm11, [rbp+16]		# c2
	movsd	%xmm12, [rbp+24]		# c3
	movsd	%xmm13, [rbp+32]		# smalldens
	movsd	%xmm14, [rbp+40]		# smalle

	# theta = c3*dt, gamma = theta/dx -- already computed? No, I overwrote xmm12.
	movsd	%xmm15, %r8			# dt
	vmulsd	%xmm15, %xmm15, %xmm12		# theta = c3*dt
	vdivsd	%xmm15, %xmm15, %r9		# gamma = theta/dx
	# gamma in xmm15

	# Reload U0
	movsd	%xmm0, [r13]		# rho0
	movsd	%xmm1, [r13+8]		# vx0
	movsd	%xmm2, [r13+16]		# vy0
	movsd	%xmm3, [r13+24]		# vz0
	movsd	%xmm4, [r13+32]		# q0
	vmulsd	%xmm5, %xmm0, %xmm1		# U0[1]
	vmulsd	%xmm6, %xmm0, %xmm2		# U0[2]
	vmulsd	%xmm7, %xmm0, %xmm3		# U0[3]
	vmulsd	%xmm8, %xmm0, %xmm4		# U0[4]

	# Reload Us
	movsd	%xmm9, [r14]		# rho_s
	movsd	%xmm0, [r14+8]		# vx_s
	vmulsd	%xmm0, %xmm9, %xmm0		# Us[1]
	movsd	%xmm1, [r14+16]		# vy_s
	vmulsd	%xmm1, %xmm9, %xmm1		# Us[2]
	movsd	%xmm2, [r14+24]		# vz_s
	vmulsd	%xmm2, %xmm9, %xmm2		# Us[3]
	movsd	%xmm3, [r14+32]		# q_s
	vmulsd	%xmm3, %xmm9, %xmm3		# Us[4]

	# U0: xmm0=rho0, xmm5, xmm6, xmm7, xmm8
	# Us: xmm9, xmm0, xmm1, xmm2, xmm3 -- but xmm0 is used for both!
	# Let me be very careful with register assignments.

	# Let me use a completely different approach with minimal register conflicts.

	# I'll compute each of the 5 U components separately, loading what I need.

	# U[0] = c1*rho0 + c2*rho_s + gamma*(Fm- - Fm+)
	movsd	%xmm0, [r13]		# rho0
	movsd	%xmm1, [r14]		# rho_s
	vmulsd	%xmm2, %xmm0, %xmm10		# c1*rho0
	vmulsd	%xmm3, %xmm1, %xmm11		# c2*rho_s
	vaddsd	%xmm2, %xmm2, %xmm3		# c1*rho0 + c2*rho_s
	movsd	%xmm4, [r15]		# Fm-
	movsd	%xmm5, [r15+40]		# Fm+
	vsubsd	%xmm4, %xmm4, %xmm5		# Fm- - Fm+
	vmulsd	%xmm4, %xmm4, %xmm15		# gamma*(Fm- - Fm+)
	vaddsd	%xmm2, %xmm2, %xmm4		# U[0] = rho~
	# Save rho~
	movsd	[r14-40], %xmm2		# temporary storage

	# U[1] = c1*rho0*vx0 + c2*rho_s*vx_s + gamma*(Fx- - Fx+)
	movsd	%xmm0, [r13]		# rho0
	movsd	%xmm1, [r13+8]		# vx0
	vmulsd	%xmm0, %xmm0, %xmm1		# rho0*vx0
	movsd	%xmm3, [r14]		# rho_s
	movsd	%xmm4, [r14+8]		# vx_s
	vmulsd	%xmm3, %xmm3, %xmm4		# rho_s*vx_s
	vmulsd	%xmm0, %xmm0, %xmm10		# c1*rho0*vx0
	vmulsd	%xmm3, %xmm3, %xmm11		# c2*rho_s*vx_s
	vaddsd	%xmm0, %xmm0, %xmm3		# sum
	movsd	%xmm3, [r15+8]		# Fx-
	movsd	%xmm4, [r15+48]		# Fx+
	vsubsd	%xmm3, %xmm3, %xmm4		# Fx- - Fx+
	vmulsd	%xmm3, %xmm3, %xmm15		# gamma*(Fx- - Fx+)
	vaddsd	%xmm0, %xmm0, %xmm3		# U[1] = m~x
	movsd	[r14-32], %xmm0		# temporary storage

	# U[2] = c1*rho0*vy0 + c2*rho_s*vy_s + gamma*(Fy- - Fy+)
	movsd	%xmm0, [r13+16]		# vy0
	vmulsd	%xmm1, [r13], %xmm0		# rho0*vy0
	movsd	%xmm2, [r14+16]		# vy_s
	vmulsd	%xmm2, [r14], %xmm2		# rho_s*vy_s
	vmulsd	%xmm1, %xmm1, %xmm10		# c1*rho0*vy0
	vmulsd	%xmm2, %xmm2, %xmm11		# c2*rho_s*vy_s
	vaddsd	%xmm1, %xmm1, %xmm2
	movsd	%xmm2, [r15+16]		# Fy-
	movsd	%xmm3, [r15+56]		# Fy+
	vsubsd	%xmm2, %xmm2, %xmm3
	vmulsd	%xmm2, %xmm2, %xmm15
	vaddsd	%xmm1, %xmm1, %xmm2		# U[2] = m~y
	movsd	[r14-24], %xmm1		# temporary storage

	# U[3] = c1*rho0*vz0 + c2*rho_s*vz_s + gamma*(Fz- - Fz+)
	movsd	%xmm0, [r13+24]		# vz0
	vmulsd	%xmm1, [r13], %xmm0		# rho0*vz0
	movsd	%xmm2, [r14+24]		# vz_s
	vmulsd	%xmm2, [r14], %xmm2		# rho_s*vz_s
	vmulsd	%xmm1, %xmm1, %xmm10		# c1*rho0*vz0
	vmulsd	%xmm2, %xmm2, %xmm11		# c2*rho_s*vz_s
	vaddsd	%xmm1, %xmm1, %xmm2
	movsd	%xmm2, [r15+24]		# Fz-
	movsd	%xmm3, [r15+64]		# Fz+
	vsubsd	%xmm2, %xmm2, %xmm3
	vmulsd	%xmm2, %xmm2, %xmm15
	vaddsd	%xmm1, %xmm1, %xmm2		# U[3] = m~z
	movsd	[r14-16], %xmm1		# temporary storage

	# U[4] = c1*rho0*q0 + c2*rho_s*q_s + gamma*(Fe- - Fe+)
	movsd	%xmm0, [r13+32]		# q0
	vmulsd	%xmm1, [r13], %xmm0		# rho0*q0
	movsd	%xmm2, [r14+32]		# q_s
	vmulsd	%xmm2, [r14], %xmm2		# rho_s*q_s
	vmulsd	%xmm1, %xmm1, %xmm10		# c1*rho0*q0
	vmulsd	%xmm2, %xmm2, %xmm11		# c2*rho_s*q_s
	vaddsd	%xmm1, %xmm1, %xmm2
	movsd	%xmm2, [r15+32]		# Fe-
	movsd	%xmm3, [r15+72]		# Fe+
	vsubsd	%xmm2, %xmm2, %xmm3
	vmulsd	%xmm2, %xmm2, %xmm15
	vaddsd	%xmm1, %xmm1, %xmm2		# U[4] = E~
	movsd	[r14-8], %xmm1		# temporary storage

	# Now: rho~ in [r14-40], m~x in [r14-32], m~y in [r14-24], m~z in [r14-16], E~ in [r14-8]

	# rho+ = max(rho~, smalldens)
	movsd	%xmm0, [r14-40]		# rho~
	vmaxsd	%xmm0, %xmm0, %xmm13		# rho+

	# vx+ = m~x / rho+
	movsd	%xmm1, [r14-32]
	vdivsd	%xmm1, %xmm1, %xmm0		# vx+

	# vy+ = m~y / rho+
	movsd	%xmm2, [r14-24]
	vdivsd	%xmm2, %xmm2, %xmm0		# vy+

	# vz+ = m~z / rho+
	movsd	%xmm3, [r14-16]
	vdivsd	%xmm3, %xmm3, %xmm0		# vz+

	# q+ = max(smalle, E~/rho+)
	movsd	%xmm4, [r14-8]
	vdivsd	%xmm4, %xmm4, %xmm0		# E~/rho+
	vmaxsd	%xmm4, %xmm4, %xmm14		# q+

	# k+ = 0.5 * (vx+^2 + vy+^2 + vz+^2)
	vmulsd	%xmm5, %xmm1, %xmm1		# vx+^2
	vmulsd	%xmm6, %xmm2, %xmm2		# vy+^2
	vmulsd	%xmm7, %xmm3, %xmm3		# vz+^2
	vaddsd	%xmm5, %xmm5, %xmm6
	vaddsd	%xmm5, %xmm5, %xmm7
	vmulsd	%xmm5, %xmm5, [Lhalf]		# k+

	# e+ = max(smalle, q+ - k+)
	vsubsd	%xmm4, %xmm4, %xmm5		# q+ - k+
	vmaxsd	%xmm4, %xmm4, %xmm14		# e+

	# Write to s[i]: rho+, vx+, vy+, vz+, q+, e+
	movsd	[r14],   %xmm0		# rho+
	movsd	[r14+8],  %xmm1		# vx+
	movsd	[r14+16], %xmm2		# vy+
	movsd	[r14+24], %xmm3		# vz+
	movsd	[r14+32], %xmm4		# Wait, xmm4 is e+ now. I need q+ at +32.
	
	# Oops, I lost q+. Let me reload it.
	movsd	%xmm5, [r14-8]
	vdivsd	%xmm5, %xmm5, %xmm0		# E~/rho+
	vmaxsd	%xmm5, %xmm5, %xmm14		# q+
	
	# But then I need to recompute e+ since I used xmm4 for e+
	# Let me redo this part.
	
	# After computing q+ in xmm4, I computed k+ in xmm5, then e+ in xmm4 (overwriting q+)
	# So I need to store q+ before computing e+.
	
	# Let me redo the last section properly.
	
	# Reload rho~
	movsd	%xmm0, [r14-40]
	vmaxsd	%xmm0, %xmm0, %xmm13		# rho+

	movsd	%xmm1, [r14-32]
	vdivsd	%xmm1, %xmm1, %xmm0		# vx+
	movsd	%xmm2, [r14-24]
	vdivsd	%xmm2, %xmm2, %xmm0		# vy+
	movsd	%xmm3, [r14-16]
	vdivsd	%xmm3, %xmm3, %xmm0		# vz+

	movsd	%xmm4, [r14-8]
	vdivsd	%xmm4, %xmm4, %xmm0		# E~/rho+
	vmaxsd	%xmm4, %xmm4, %xmm14		# q+

	# Store q+ temporarily
	movsd	[r14-48], %xmm4		# save q+

	# k+ = 0.5*(vx+^2 + vy+^2 + vz+^2)
	vmulsd	%xmm5, %xmm1, %xmm1
	vmulsd	%xmm6, %xmm2, %xmm2
	vmulsd	%xmm7, %xmm3, %xmm3
	vaddsd	%xmm5, %xmm5, %xmm6
	vaddsd	%xmm5, %xmm5, %xmm7
	vmulsd	%xmm5, %xmm5, [Lhalf]		# k+

	# e+ = max(smalle, q+ - k+)
	movsd	%xmm4, [r14-48]		# reload q+
	vsubsd	%xmm4, %xmm4, %xmm5		# q+ - k+
	vmaxsd	%xmm4, %xmm4, %xmm14		# e+

	# Write results
	movsd	[r14],   %xmm0		# rho+
	movsd	[r14+8],  %xmm1		# vx+
	movsd	[r14+16], %xmm2		# vy+
	movsd	[r14+24], %xmm3		# vz+
	movsd	[r14+32], [r14-48]		# q+
	movsd	[r14+40], %xmm4		# e+

	# Advance pointers
	addq	$48, %r13
	addq	$48, %r14
	addq	$40, %r15
	decq	%r12
	jmp	L_loop

L_end:
	# Clean up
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

	.size spark_rkupdate, .-spark_rkupdate
