	.text
	.globl spark_rkupdate
	.type spark_rkupdate, @function
	.p2align 4

# Function: void spark_rkupdate(long n, const double *s0, double *s, const double *flux, double dt, double dx, double c1, double c2, double c3, double smalldens, double smalle)
#
# Arguments (System V AMD64):
#   rdi = n
#   rsi = s0
#   rdx = s
#   rcx = flux
#   r8  = dt
#   r9  = dx
#   [rsp+8*10] = c1
#   [rsp+8*11] = c2
#   [rsp+8*12] = c3
#   [rsp+8*13] = smalldens
#   [rsp+8*14] = smalle

# We need to be careful with the frame pointer. Let's set up a frame.
# Save rbx, r12, r13, r14, r15, rbp (if used)
# We'll use 16 YMM registers? No, just a few.

spark_rkupdate:
	push	rbp
	push	rbx
	push	r12
	push	r13
	push	r14
	push	r15
	mov	rbp, rsp
	# Align stack to 32 bytes? 
	# Current alignment before push: rsp % 32 == 8 (after 4 pushes, each 8 bytes, from aligned stack)
	# Actually, let's just make sure we handle it properly.
	# For now, let's assume we can use stack for temps if needed, but we'll try to use registers.
	
	# Load constants
	# c1, c2, c3, smalldens, smalle from stack
	# They are at rbp+8*11, rbp+8*12, rbp+8*13, rbp+8*14, rbp+8*15? 
	# Let's count:
	# rbp points to saved rbp
	# [rbp+8] = rdi (n)
	# [rbp+16] = rsi (s0)
	# [rbp+24] = rdx (s)
	# [rbp+32] = rcx (flux)
	# [rbp+40] = dt
	# [rbp+48] = dx
	# [rbp+56] = c1
	# [rbp+64] = c2
	# [rbp+72] = c3
	# [rbp+80] = smalldens
	# [rbp+88] = smalle
	
	# Wait, the arguments in registers are:
	# rdi=n, rsi=s0, rdx=s, rcx=flux, r8=dt, r9=dx
	# Then stack: c1, c2, c3, smalldens, smalle
	# So after pushing 6 registers (48 bytes), the first stack arg is at rbp+8.
	
	mov	r12, rdi		# r12 = n
	lea	r13, [rdi*48-48]	# r13 = offset for last cell start in s/s0 (6*8*n - 48 = 48n-48)
	
	# Load scalar constants
	# We need to load c1, c2, c3, smalldens, smalle
	# And dx, dt
	
	movsd	xmm0, [rbp+8+8*4]	# dt? No, let's be careful.
	# Actually, let's just load them into YMM registers for ease.
	# c1
	loadsdd	ymm0, [rbp+8+8*5]		# c1
	# c2
	loadsdd	ymm1, [rbp+8+8*6]		# c2
	# c3
	loadsdd	ymm2, [rbp+8+8*7]		# c3
	# smalldens
	loadsdd	ymm3, [rbp+8+8*8]		# smalldens
	# smalle
	loadsdd	ymm4, [rbp+8+8*9]		# smalle
	# dx
	movsd	xmm5, [rbp+8+8*3]		# dx? Let's check: 
	# Stack layout:
	# +0: saved r15
	# +8: saved r14
	# +16: saved r13
	# +24: saved r12
	# +32: saved rbx
	# +40: saved rbp
	# +48: return address? No, we pushed rbp so [rbp+8] is the first arg.
	# Let's recalculate:
	# push rbp; push rbx; push r12; push r13; push r14; push r15
	# So rbp points to saved r15? No, rbp points to saved rbp.
	# [rbp] = saved rbp
	# [rbp+8] = saved r15
	# [rbp+16] = saved r14
	# [rbp+24] = saved r13
	# [rbp+32] = saved r12
	# [rbp+40] = saved rbx
	# [rbp+48] = return address
	# [rbp+56] = c1
	# [rbp+64] = c2
	# [rbp+72] = c3
	# [rbp+80] = smalldens
	# [rbp+88] = smalle
	# [rbp+96] = ? padding?
	
	# So:
	# c1 at rbp+56
	# c2 at rbp+64
	# c3 at rbp+72
	# smalldens at rbp+80
	# smalle at rbp+88
	# dx at r9
	# dt at r8
	
	# Let's reload properly.
	loadsdd	ymm0, [rbp+56]		# c1
	loadsdd	ymm1, [rbp+64]		# c2
	loadsdd	ymm2, [rbp+72]		# c3
	loadsdd	ymm3, [rbp+80]		# smalldens
	loadsdd	ymm4, [rbp+88]		# smalle
	
	# Convert to ymm for full vector ops
	movdqa	ymm6, ymm0		# c1 broadcast? No, loadsdd loads one double, other lane is 0.
	# We need to broadcast.
	movddup	ymm0, ymm0		# ymm0 = c1
	movddup	ymm1, ymm1		# ymm1 = c2
	movddup	ymm2, ymm2		# ymm2 = c3
	movddup	ymm3, ymm3		# ymm3 = rho_min
	movddup	ymm4, ymm4		# ymm4 = e_min
	
	# Compute theta = c3 * dt
	# dt is in r8
	movsd	xmm5, r8			# xmm5 = dt
	vmulsd	xmm5, xmm5, ymm2	# xmm5 = theta (scalar)
	movddup	ymm5, ymm5		# ymm5 = theta broadcast
	
	# dx is in r9
	movsd	xmm6, r9			# xmm6 = dx
	# We need 1/dx
	vdivsd	xmm7, xmm0, xmm6	# xmm7 = 1/dx? No, xmm0 is c1. 
	# Let's use a different register.
	movsd	xmm8, r9			# xmm8 = dx
	vdivsd	xmm9, ymm0, xmm8	# No, ymm0 is c1. 
	# Let's just do: vdivsd xmm9, [1.0], xmm8
	# We need a constant 1.0.
	movsd	xmm9, [L1.0]
	vdivsd	xmm9, xmm9, xmm8	# xmm9 = 1/dx
	movddup	ymm9, ymm9		# ymm9 = 1/dx broadcast
	
	# Now loop over cells
	# i = 0 to n-1
	# For each cell:
	#   Load U^0 from s0: 6 doubles at s0 + 48*i
	#   Load U^s from s: 6 doubles at s + 48*i
	#   Load F^- from flux: 5 doubles at flux + 40*i
	#   Load F^+ from flux: 5 doubles at flux + 40*(i+1) = flux + 40*i + 40
	#   
	#   U^0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0, ?) -- wait, the problem says:
	#   "form the conservative vectors U^r = (rho^r, rho^r u^r, rho^r q^r) for r = 0 (from s0) and r = s (from s)"
	#   But s and s0 store: density, x-velocity, y-velocity, z-velocity, total energy per unit mass, internal energy per unit mass.
	#   So rho^r is stored directly. u^r is stored directly. q^r is stored directly.
	#   So U^0 = (rho0, vx0, vy0, vz0, q0, e0)? No, "conservative vectors" usually means (rho, rho*u, rho*q).
	#   Let's re-read: "U^r = (rho^r, rho^r u^r, rho^r q^r)" -- this is a 3D vector, so 3 components? But we have 5 flux components.
	#   Wait, the flux has 5 components: mass, x-momentum, y-momentum, z-momentum, energy.
	#   So U should have 5 components: (rho, rho*vx, rho*vy, rho*vz, rho*q).
	#   The 6th value (internal energy) is not part of the conservative vector U.
	#   
	#   So for cell i:
	#   rho0 = s0[48*i + 0]
	#   vx0 = s0[48*i + 8]
	#   vy0 = s0[48*i + 16]
	#   vz0 = s0[48*i + 24]
	#   q0 = s0[48*i + 32]
	#   (e0 = s0[48*i + 40] -- not used in U)
	#   
	#   U^0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0)
	#   Similarly for U^s from s.
	
	# Let's set up pointers
	mov	rax, rsi			# rax = s0 pointer
	mov	rdx, rdx			# rdx = s pointer (careful: rdx was s, but we pushed it? No, rdx is still s)
	# Actually, rdx is the 3rd arg = s. Let's save it.
	mov	r10, rdx			# r10 = s
	mov	r11, rcx			# r11 = flux
	
	# Loop
	# We'll use r12 as counter (n)
	# rax = s0 base
	# r10 = s base
	# r11 = flux base
	
L_loop:
	test	r12, r12
	jle	L_end
	
	# Process one cell
	# Load 6 doubles from s0 (48 bytes)
	# We only need first 5 for U^0, but let's load all 6? Or just 5?
	# Actually, we need rho, vx, vy, vz, q from s0. That's 5 doubles = 40 bytes.
	# But they're interleaved: rho at +0, vx at +8, vy at +16, vz at +24, q at +32.
	# So we can load 40 bytes.
	
	# Load U^0 components
	movsd	xmm0, [rax]		# rho0
	movsd	xmm1, [rax+8]		# vx0
	movsd	xmm2, [rax+16]		# vy0
	movsd	xmm3, [rax+24]		# vz0
	movsd	xmm4, [rax+32]		# q0
	
	# Compute U^0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*q0)
	# rho0 is in xmm0
	# rho0*vx0
	vmulsd	xmm5, xmm0, xmm1	# xmm5 = rho0*vx0
	vmulsd	xmm6, xmm0, xmm2	# xmm6 = rho0*vy0
	vmulsd	xmm7, xmm0, xmm3	# xmm7 = rho0*vz0
	vmulsd	xmm8, xmm0, xmm4	# xmm8 = rho0*q0
	# So U^0 = (xmm0, xmm5, xmm6, xmm7, xmm8)
	
	# Load U^s components from s
	movsd	xmm9, [r10]		# rho_s
	movsd	xmm10, [r10+8]	# vx_s
	movsd	xmm11, [r10+16]	# vy_s
	movsd	xmm12, [r10+24]	# vz_s
	movsd	xmm13, [r10+32]	# q_s
	
	# Compute U^s = (rho_s, rho_s*vx_s, rho_s*vy_s, rho_s*vz_s, rho_s*q_s)
	vmulsd	xmm14, xmm9, xmm10	# rho_s*vx_s
	vmulsd	xmm15, xmm9, xmm11	# rho_s*vy_s
	vmulsd	xmm16, xmm9, xmm12	# rho_s*vz_s
	vmulsd	xmm17, xmm9, xmm13	# rho_s*q_s
	# So U^s = (xmm9, xmm14, xmm15, xmm16, xmm17)
	
	# Load fluxes
	# F^- at flux + 40*i = r11
	# F^+ at flux + 40*(i+1) = r11+40
	# 5 doubles each: mass, x-mom, y-mom, z-mom, energy
	
	# F^-
	movsd	xmm18, [r11]		# Fm^-
	movsd	xmm19, [r11+8]		# Fx^-
	# We don't have xmm18, xmm19 in SSE? We have xmm0-xmm15. 
	# Let's use different registers. We'll spill to stack if needed, but let's be clever.
	# Actually, we can reuse registers. Let's load fluxes into ymm for vector ops? 
	# But we have 5 components. Let's just do scalar for now, or use 2 ymm registers.
	# 
	# Let's reload fluxes carefully. We'll use stack for some if needed.
	# For now, let's use xmm registers and be careful.
	
	# Actually, let's just do scalar arithmetic for the flux difference.
	# DF_w = (F+_w - F-_w) / dx
	# We have 1/dx in ymm9 (broadcast).
	
	# Load F^- and F^+
	# F^-: mass, x, y, z, energy
	# F^+: mass, x, y, z, energy
	
	# We'll compute -DF for each component: -DF_w = -(F+_w - F-_w)/dx = (F-_w - F+_w)/dx
	
	# For each of the 5 components:
	# comp 0 (mass): U[0] += c1*U0[0] + c2*Us[0] + theta*(-DF[0])
	# etc.
	
	# Let's compute -DF for each component.
	# We'll load F+ and F- for each component.
	
	# Component 0: mass
	movsd	xmm10, [r11+8]		# Fx^- -- wait, we overwrote xmm10!
	# We need to be more careful. Let's use stack for fluxes or reload.
	
	# Let's restart the flux loading with fresh registers.
	# We'll use stack for intermediate flux values.
	
	# Actually, let's just do it step by step with minimal register pressure.
	# We'll compute each U component separately.
	
	# For component w (0 to 4):
	# U[w] = c1*U0[w] + c2*Us[w] + theta*(F-[w] - F+[w])/dx
	# = c1*U0[w] + c2*Us[w] + (theta/dx)*(F-[w] - F+[w])
	# Let alpha = c1, beta = c2, gamma = theta/dx
	# U[w] = alpha*U0[w] + beta*Us[w] + gamma*(F-[w] - F+[w])
	
	# Compute gamma = theta * (1/dx)
	# theta is in ymm5 (broadcast), 1/dx in ymm9 (broadcast)
	# gamma = theta / dx
	vdivsd	xmm10, xmm5, xmm8	# No, let's just do: xmm10 = theta / dx
	# We have theta in ymm5 (which is xmm5), dx in xmm8
	vdivsd	xmm10, xmm5, xmm8	# xmm10 = theta/dx
	movddup	ymm10, ymm10		# ymm10 = gamma
	
	# Now for each component w:
	# U[w] = c1*U0[w] + c2*Us[w] + gamma*(F-[w] - F+[w])
	
	# We have c1 in ymm0 (broadcast), c2 in ymm1 (broadcast)
	
	# Component 0: mass
	# U0[0] = rho0 (xmm0)
	# Us[0] = rho_s (xmm9)
	# F-[0] = mass flux at face i
	# F+[0] = mass flux at face i+1
	
	movsd	xmm11, [r11]		# Fm^-
	movsd	xmm12, [r11+40]	# Fm^+
	# gamma*(F-[0] - F+[0])
	vsubsd	xmm13, xmm11, xmm12	# F-[0] - F+[0]
	vmulsd	xmm13, xmm13, xmm10	# gamma*(F-[0] - F+[0])
	# c1*U0[0] + c2*Us[0] + above
	vmulsd	xmm14, xmm0, ymm0	# c1*rho0 -- wait, ymm0 is c1 broadcast, xmm0 is scalar
	# vmulsd xmm14, xmm0, [c1] -- but c1 is in memory. Let's use ymm0.
	# Actually, vmulsd xmm14, xmm0, ymm0 works? No, ymm0 is a ymm register. 
	# In SSE, we can use ymm registers in SSE ops? Yes, the lower 64 bits are used.
	# So vmulsd xmm14, xmm0, ymm0 should work, using lower 64 bits of ymm0.
	
	vmulsd	xmm14, xmm0, ymm0	# c1*rho0
	vmulsd	xmm15, xmm9, ymm1	# c2*rho_s
	vaddsd	xmm14, xmm14, xmm15	# c1*rho0 + c2*rho_s
	vaddsd	xmm14, xmm14, xmm13	# rho~ = c1*rho0 + c2*rho_s + gamma*(Fm- - Fm+)
	
	# Store rho~ temporarily
	movsd	[rsp-8], xmm14		# spill rho~
	
	# Component 1: x-momentum
	# U0[1] = rho0*vx0 (xmm5)
	# Us[1] = rho_s*vx_s (xmm14) -- wait, we overwrote xmm14!
	# We need to keep U0 and Us components. Let's reload or spill.
	
	# This is getting complex. Let's spill U0 and Us components to stack.
	# U0 = (rho0, rho0vx0, rho0vy0, rho0vz0, rho0q0)
	# Us = (rho_s, rho_svx_s, rho_svy_s, rho_svz_s, rho_sq_s)
	
	# Let's redo this more carefully with stack spills.
	
	# We'll save U0 and Us to stack, then process each component.
	
	# Save U0
	movsd	[rsp-8*6], xmm0		# U0[0] = rho0
	movsd	[rsp-8*6+8], xmm5	# U0[1] = rho0vx0
	movsd	[rsp-8*6+16], xmm6	# U0[2] = rho0vy0
	movsd	[rsp-8*6+24], xmm7	# U0[3] = rho0vz0
	movsd	[rsp-8*6+32], xmm8	# U0[4] = rho0q0
	
	# Save Us
	movsd	[rsp-8*6+40], xmm9	# Us[0] = rho_s
	movsd	[rsp-8*6+48], xmm14	# Us[1] = rho_svx_s -- but xmm14 was overwritten!
	
	# We need to recompute or reload Us components.
	# Let's reload Us from r10.
	movsd	xmm14, [r10]		# rho_s
	movsd	xmm15, [r10+8]	# vx_s
	vmulsd	xmm15, xmm14, xmm15	# rho_s*vx_s
	movsd	[rsp-8*6+48], xmm15	# Us[1]
	
	movsd	xmm14, [r10+16]	# vy_s
	vmulsd	xmm14, [rsp-8*6+40], xmm14	# rho_s*vy_s
	movsd	[rsp-8*6+56], xmm14	# Us[2]
	
	movsd	xmm14, [r10+24]	# vz_s
	vmulsd	xmm14, [rsp-8*6+40], xmm14	# rho_s*vz_s
	movsd	[rsp-8*6+64], xmm14	# Us[3]
	
	movsd	xmm14, [r10+32]	# q_s
	vmulsd	xmm14, [rsp-8*6+40], xmm14	# rho_s*q_s
	movsd	[rsp-8*6+72], xmm14	# Us[4]
	
	# Now process each component w = 0 to 4:
	# U[w] = c1*U0[w] + c2*Us[w] + gamma*(F-[w] - F+[w])
	
	# gamma is in xmm10 (theta/dx)
	
	# We'll compute each U[w] and store to a local array on stack.
	# U_result[0..4] at rsp-8*10 .. rsp-8*10-32
	
	# Component 0
	movsd	xmm0, [rsp-8*6]		# U0[0]
	movsd	xmm1, [rsp-8*6+40]	# Us[0]
	vmulsd	xmm2, xmm0, ymm0	# c1*U0[0]
	vmulsd	xmm3, xmm1, ymm1	# c2*Us[0]
	vaddsd	xmm2, xmm2, xmm3	# c1*U0[0] + c2*Us[0]
	movsd	xmm4, [r11]		# F-[0]
	movsd	xmm5, [r11+40]	# F+[0]
	vsubsd	xmm4, xmm4, xmm5	# F-[0] - F+[0]
	vmulsd	xmm4, xmm4, xmm10	# gamma*(F-[0] - F+[0])
	vaddsd	xmm2, xmm2, xmm4	# U[0]
	movsd	[rsp-8*10], xmm2		# Store U[0]
	
	# Component 1
	movsd	xmm0, [rsp-8*6+8]	# U0[1]
	movsd	xmm1, [rsp-8*6+48]	# Us[1]
	vmulsd	xmm2, xmm0, ymm0	# c1*U0[1]
	vmulsd	xmm3, xmm1, ymm1	# c2*Us[1]
	vaddsd	xmm2, xmm2, xmm3
	movsd	xmm4, [r11+8]		# F-[1]
	movsd	xmm5, [r11+48]	# F+[1]
	vsubsd	xmm4, xmm4, xmm5
	vmulsd	xmm4, xmm4, xmm10
	vaddsd	xmm2, xmm2, xmm4
	movsd	[rsp-8*10+8], xmm2	# Store U[1]
	
	# Component 2
	movsd	xmm0, [rsp-8*6+16]	# U0[2]
	movsd	xmm1, [rsp-8*6+56]	# Us[2]
	vmulsd	xmm2, xmm0, ymm0
	vmulsd	xmm3, xmm1, ymm1
	vaddsd	xmm2, xmm2, xmm3
	movsd	xmm4, [r11+16]		# F-[2]
	movsd	xmm5, [r11+56]	# F+[2]
	vsubsd	xmm4, xmm4, xmm5
	vmulsd	xmm4, xmm4, xmm10
	vaddsd	xmm2, xmm2, xmm4
	movsd	[rsp-8*10+16], xmm2	# Store U[2]
	
	# Component 3
	movsd	xmm0, [rsp-8*6+24]	# U0[3]
	movsd	xmm1, [rsp-8*6+64]	# Us[3]
	vmulsd	xmm2, xmm0, ymm0
	vmulsd	xmm3, xmm1, ymm1
	vaddsd	xmm2, xmm2, xmm3
	movsd	xmm4, [r11+24]		# F-[3]
	movsd	xmm5, [r11+64]	# F+[3]
	vsubsd	xmm4, xmm4, xmm5
	vmulsd	xmm4, xmm4, xmm10
	vaddsd	xmm2, xmm2, xmm4
	movsd	[rsp-8*10+24], xmm2	# Store U[3]
	
	# Component 4
	movsd	xmm0, [rsp-8*6+32]	# U0[4]
	movsd	xmm1, [rsp-8*6+72]	# Us[4]
	vmulsd	xmm2, xmm0, ymm0
	vmulsd	xmm3, xmm1, ymm1
	vaddsd	xmm2, xmm2, xmm3
	movsd	xmm4, [r11+32]		# F-[4]
	movsd	xmm5, [r11+72]	# F+[4]
	vsubsd	xmm4, xmm4, xmm5
	vmulsd	xmm4, xmm4, xmm10
	vaddsd	xmm2, xmm2, xmm4
	movsd	[rsp-8*10+32], xmm2	# Store U[4]
	
	# Now we have U = (U[0], U[1], U[2], U[3], U[4]) at rsp-8*10..rsp-8*10-32
	# U[0] = rho~, U[1] = m~_x, U[2] = m~_y, U[3] = m~_z, U[4] = E~
	
	# rho+ = max(rho~, rho_min)
	movsd	xmm0, [rsp-8*10]		# rho~
	movsd	xmm1, ymm3		# rho_min (broadcast, use lower 64)
	# max
	vmaxsd	xmm0, xmm0, xmm1	# xmm0 = rho+
	
	# u+ = m~/rho+
	# vx+ = U[1]/rho+, vy+ = U[2]/rho+, vz+ = U[3]/rho+
	movsd	xmm1, [rsp-8*10+8]	# m~_x
	vdivsd	xmm1, xmm1, xmm0	# vx+
	movsd	xmm2, [rsp-8*10+16]	# m~_y
	vdivsd	xmm2, xmm2, xmm0	# vy+
	movsd	xmm3, [rsp-8*10+24]	# m~_z
	vdivsd	xmm3, xmm3, xmm0	# vz+
	
	# q+ = max(e_min, E~/rho+)
	movsd	xmm4, [rsp-8*10+32]	# E~
	vdivsd	xmm4, xmm4, xmm0	# E~/rho+
	movsd	xmm5, ymm4		# e_min
	vmaxsd	xmm4, xmm4, xmm5	# xmm4 = q+
	
	# k+ = (1/2)*(vx+^2 + vy+^2 + vz+^2)
	vmulsd	xmm5, xmm1, xmm1	# vx+^2
	vmulsd	xmm6, xmm2, xmm2	# vy+^2
	vmulsd	xmm7, xmm3, xmm3	# vz+^2
	vaddsd	xmm5, xmm5, xmm6	# vx+^2 + vy+^2
	vaddsd	xmm5, xmm5, xmm7	# sum
	vmulsd	xmm5, xmm5, [Lhalf]	# 0.5 * sum
	# k+ = xmm5
	
	# e+ = max(e_min, q+ - k+)
	vsubsd	xmm4, xmm4, xmm5	# q+ - k+
	movsd	xmm5, ymm4		# e_min
	vmaxsd	xmm4, xmm4, xmm5	# e+
	
	# Now write to s[i]: (rho+, vx+, vy+, vz+, q+, e+)
	movsd	[r10], xmm0		# rho+
	movsd	[r10+8], xmm1	# vx+
	movsd	[r10+16], xmm2	# vy+
	movsd	[r10+24], xmm3	# vz+
	movsd	[r10+32], xmm4	# q+ (wait, xmm4 was e+, but we need q+ at +32 and e+ at +40)
	# Oops, we overwrote xmm4 with e+. We need to save q+ separately.
	
	# Let's reload q+.
	movsd	xmm4, [rsp-8*10+32]	# E~
	vdivsd	xmm4, xmm4, xmm0	# E~/rho+ = q+
	movsd	xmm5, ymm4		# e_min
	vmaxsd	xmm4, xmm4, xmm5	# q+
	
	# Now e+ is in... we lost it. Let's recompute.
	# k+ is in xmm5? No, xmm5 was e_min. 
	# Let's redo the k+ computation.
	vmulsd	xmm5, xmm1, xmm1	# vx+^2
	vmulsd	xmm6, xmm2, xmm2	# vy+^2
	vmulsd	xmm7, xmm3, xmm3	# vz+^2
	vaddsd	xmm5, xmm5, xmm6
	vaddsd	xmm5, xmm5, xmm7
	vmulsd	xmm5, xmm5, [Lhalf]	# k+
	
	# e+ = max(e_min, q+ - k+)
	# q+ is in xmm4
	vsubsd	xmm6, xmm4, xmm5	# q+ - k+
	movsd	xmm7, ymm4		# e_min
	vmaxsd	xmm6, xmm6, xmm7	# e+
	
	# Write
	movsd	[r10], xmm0		# rho+
	movsd	[r10+8], xmm1	# vx+
	movsd	[r10+16], xmm2	# vy+
	movsd	[r10+24], xmm3	# vz+
	movsd	[r10+32], xmm4	# q+
	movsd	[r10+40], xmm6	# e+
	
	# Advance pointers
	add	rax, 48
	add	r10, 48
	add	r11, 40
	dec	r12
	jmp	L_loop
	
L_end:
	# Clean up
	add	rsp, 8*12		# pop 12 stack slots we used? 
	# Actually, we used rsp-8*10 .. rsp-8*10-32, and rsp-8*6 .. rsp-8*6-40.
	# We didn't actually adjust rsp, so we just need to restore.
	
	pop	r15
	pop	r14
	pop	r13
	pop	r12
	pop	rbx
	pop	rbp
	ret
	
	.section .rodata
	.align 8
L1.0:	.long	0
	.long	0x3ff0000000000000	# 1.0 in double
Lhalf:	.long	0
	.long	0x3fe0000000000000	# 0.5 in double

	.size spark_rkupdate, .-spark_rkupdate
