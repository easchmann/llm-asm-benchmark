	.file	"spark_riemann.S"
	.text
	.globl spark_riemann
	.type spark_riemann, @function

spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10
	pushq	%rbx
	subq	$256, %rsp
	andq	$-32, %rsp

	# System V calling convention:
	# %rdi = n
	# %rsi = qm
	# %rdx = qp
	# %rcx = shock
	# %r8  = hybrid
	# %xmm0 = tiny
	# %xmm1 = flux

	movq	%rdi, %r10      # n
	movq	%rsi, %r11      # qm
	movq	%rdx, %r12      # qp
	movq	%rcx, %r13      # shock
	movq	%r8, %r14       # hybrid
	movsd	%xmm0, %xmm15  # tiny
	movq	%xmm1, %r15     # flux

	# Constants: load from local stack or use movabs
	# 0.0
	movabs $0, %rax
	movsd	%xmm0, %xmm0  # will overwrite, let's just set xmm16 to 0.0
	# Use a cleaner approach: store constants on stack
	# Offset 0: zero (8 bytes)
	# Offset 8: half (0.5) (8 bytes)
	# Offset 16: S_L
	# Offset 24: S_R
	# Offset 32: E_L
	# Offset 40: E_R
	# Offset 48-87: F_L[0..4]
	# Offset 88-127: F_R[0..4]
	# Offset 128-167: U_L[0..4]
	# Offset 168-207: U_R[0..4]

	# Set xmm16 = 0.0, xmm17 = 0.5
	movabs $0, %rax
	movsd	%xmm0, %xmm16  # dummy, we'll store properly
	# Actually, let's just store the constants as immediates using movsd with memory
	# Or simpler: use movabs to create bit patterns

	# 0.0 in xmm16
	movabs $0, %rax
	# movsd xmm, r/m64 doesn't take immediate. Let's store to stack then load.
	# Store 0.0 and 0.5 to stack first
	# But we can just use movsd with a constant on stack.
	# Let's allocate a small constant area on stack.
	# We'll just store them explicitly.

	# Store 0.0 to -32(%rsp) and 0.5 to -24(%rsp)
	# Then load from there if needed, or just keep in registers.
	# Let's just set xmm16 and xmm17 properly.

	# 0.0:
	movabs $0, %rax
	movd	%rax, %xmm16
	# 0.5: 0x3FE0000000000000
	movabs $4613130121272309104, %rax  # 0x3FE0000000000000
	movd	%rax, %xmm17

	movslq	$0, %rbx

.L_loop:
	movq	%rbx, %rdi
	addq	$1, %rdi
	imulq	$56, %rdi
	addq	%r12, %rdi      # L pointer (qp + 7*(f+1)*8)

	movq	%rbx, %rsi
	addq	$1, %rsi
	imulq	$56, %rsi
	addq	%r11, %rsi      # R pointer (qm + 7*(f+1)*8)

	# Load L state
	movsd	(%rdi), %xmm0     # rho_L
	movsd	8(%rdi), %xmm1     # u_L
	movsd	16(%rdi), %xmm2    # v_L
	movsd	24(%rdi), %xmm3    # w_L
	movsd	32(%rdi), %xmm4    # p_L
	movsd	40(%rdi), %xmm5    # gamma_L
	movsd	48(%rdi), %xmm6    # eps_L

	# Load R state
	movsd	(%rsi), %xmm7     # rho_R
	movsd	8(%rsi), %xmm8     # u_R
	movsd	16(%rsi), %xmm9    # v_R
	movsd	24(%rsi), %xmm10   # w_R
	movsd	32(%rsi), %xmm11   # p_R
	movsd	40(%rsi), %xmm12   # gamma_R
	movsd	48(%rsi), %xmm13   # eps_R

	# Check zero flux conditions
	# If (0 < rho_L < tiny) or (0 < p_L < tiny) or (0 < rho_R < tiny) or (0 < p_R < tiny)
	# flux = 0
	# Otherwise proceed.

	# Note: densities and pressures are positive, so just check < tiny
	ucomisd	%xmm15, %xmm0    # rho_L < tiny?
	jnb	.L_check_pL
	jmp	.L_zero_flux

.L_check_pL:
	ucomisd	%xmm15, %xmm4    # p_L < tiny?
	jnb	.L_check_rhoR
	jmp	.L_zero_flux

.L_check_rhoR:
	ucomisd	%xmm15, %xmm7    # rho_R < tiny?
	jnb	.L_check_pR
	jmp	.L_zero_flux

.L_check_pR:
	ucomisd	%xmm15, %xmm11   # p_R < tiny?
	jnb	.L_no_zero
	jmp	.L_zero_flux

.L_no_zero:
	# a_L^2 = gamma_L * p_L / rho_L
	mulsd	%xmm4, %xmm5     # gamma_L * p_L
	divsd	%xmm0, %xmm5     # / rho_L
	sqrtsd	%xmm5, %xmm5    # c_L

	# a_R^2 = gamma_R * p_R / rho_R
	mulsd	%xmm11, %xmm12   # gamma_R * p_R
	divsd	%xmm7, %xmm12    # / rho_R
	sqrtsd	%xmm12, %xmm12  # c_R

	# S_L = min(u_L - c_L, u_R - c_R)
	movsd	%xmm1, %xmm14
	subsd	%xmm5, %xmm14    # u_L - c_L
	movsd	%xmm8, %xmm18
	subsd	%xmm12, %xmm18   # u_R - c_R
	minsd	%xmm18, %xmm14   # S_L in xmm14

	# S_R = max(u_L + c_L, u_R + c_R)
	movsd	%xmm1, %xmm19
	addsd	%xmm5, %xmm19    # u_L + c_L
	movsd	%xmm8, %xmm20
	addsd	%xmm12, %xmm20   # u_R + c_R
	maxsd	%xmm20, %xmm19   # S_R in xmm19

	# Save S_L and S_R
	movsd	%xmm14, -32(%rbp)  # S_L
	movsd	%xmm19, -24(%rbp)  # S_R

	# E_L = 0.5 * rho_L * (u_L^2 + v_L^2 + w_L^2) + eps_L
	mulsd	%xmm1, %xmm18    # u_L^2
	mulsd	%xmm2, %xmm2     # v_L^2
	addsd	%xmm2, %xmm18
	mulsd	%xmm3, %xmm3     # w_L^2
	addsd	%xmm3, %xmm18
	mulsd	%xmm0, %xmm18    # rho_L * |u|^2
	mulsd	%xmm17, %xmm18   # 0.5 * ...
	addsd	%xmm6, %xmm18    # E_L
	movsd	%xmm18, -16(%rbp)  # Save E_L

	# E_R = 0.5 * rho_R * (u_R^2 + v_R^2 + w_R^2) + eps_R
	mulsd	%xmm8, %xmm18    # u_R^2
	mulsd	%xmm9, %xmm9     # v_R^2
	addsd	%xmm9, %xmm18
	mulsd	%xmm10, %xmm10   # w_R^2
	addsd	%xmm10, %xmm18
	mulsd	%xmm7, %xmm18    # rho_R * |u|^2
	mulsd	%xmm17, %xmm18   # 0.5 * ...
	addsd	%xmm13, %xmm18   # E_R
	movsd	%xmm18, -8(%rbp)   # Save E_R

	# Compute F_L
	# F_L[0] = rho_L * u_L
	mulsd	%xmm0, %xmm18
	movsd	%xmm18, 0(%rsp)   # F_L[0]

	# F_L[1] = rho_L * u_L^2 + p_L
	mulsd	%xmm1, %xmm18    # u_L^2
	mulsd	%xmm0, %xmm18    # rho_L * u_L^2
	addsd	%xmm4, %xmm18
	movsd	%xmm18, 8(%rsp)   # F_L[1]

	# F_L[2] = rho_L * u_L * v_L
	mulsd	%xmm1, %xmm18    # u_L
	mulsd	%xmm2, %xmm18    # * v_L
	mulsd	%xmm0, %xmm18    # * rho_L
	movsd	%xmm18, 16(%rsp)  # F_L[2]

	# F_L[3] = rho_L * u_L * w_L
	mulsd	%xmm1, %xmm18
	mulsd	%xmm3, %xmm18
	mulsd	%xmm0, %xmm18
	movsd	%xmm18, 24(%rsp)  # F_L[3]

	# F_L[4] = (E_L + p_L) * u_L
	movsd	-16(%rbp), %xmm18  # E_L
	addsd	%xmm4, %xmm18
	mulsd	%xmm1, %xmm18
	movsd	%xmm18, 32(%rsp)   # F_L[4]

	# Compute F_R
	mulsd	%xmm7, %xmm18    # rho_R * u_R
	movsd	%xmm18, 40(%rsp)  # F_R[0]

	mulsd	%xmm8, %xmm18    # u_R^2
	mulsd	%xmm7, %xmm18
	addsd	%xmm11, %xmm18
	movsd	%xmm18, 48(%rsp)  # F_R[1]

	mulsd	%xmm8, %xmm18
	mulsd	%xmm9, %xmm18
	mulsd	%xmm7, %xmm18
	movsd	%xmm18, 56(%rsp)  # F_R[2]

	mulsd	%xmm8, %xmm18
	mulsd	%xmm10, %xmm18
	mulsd	%xmm7, %xmm18
	movsd	%xmm18, 64(%rsp)  # F_R[3]

	movsd	-8(%rbp), %xmm18   # E_R
	addsd	%xmm11, %xmm18
	mulsd	%xmm8, %xmm18
	movsd	%xmm18, 72(%rsp)   # F_R[4]

	# Compute U_L = (rho_L, rho_L*u_L, rho_L*v_L, rho_L*w_L, E_L)
	movsd	%xmm0, 80(%rsp)    # U_L[0]
	movsd	0(%rsp), 88(%rsp)  # U_L[1] = F_L[0]
	movsd	%xmm2, %xmm18
	mulsd	%xmm0, %xmm18
	movsd	%xmm18, 96(%rsp)   # U_L[2]
	movsd	%xmm3, %xmm18
	mulsd	%xmm0, %xmm18
	movsd	%xmm18, 104(%rsp)  # U_L[3]
	movsd	-16(%rbp), 112(%rsp)  # U_L[4] = E_L

	# Compute U_R = (rho_R, rho_R*u_R, rho_R*v_R, rho_R*w_R, E_R)
	movsd	%xmm7, 120(%rsp)   # U_R[0]
	movsd	40(%rsp), 128(%rsp)  # U_R[1] = F_R[0]
	movsd	%xmm9, %xmm18
	mulsd	%xmm7, %xmm18
	movsd	%xmm18, 136(%rsp)  # U_R[2]
	movsd	%xmm10, %xmm18
	mulsd	%xmm7, %xmm18
	movsd	%xmm18, 144(%rsp)  # U_R[3]
	movsd	-8(%rbp), 152(%rsp)   # U_R[4] = E_R

	# Check hybrid and shock
	movq	(%r13, %rbx, 8), %rax   # shock[f] (since shock is 0-indexed, and f goes 0..n)
	# Wait, shock has n+2 elements: shock[i+1] is for cell i.
	# We need shock of cell f-1 and cell f.
	# Cell f-1 -> index (f-1)+1 = f in shock array.
	# Cell f -> index f+1 in shock array.
	# So shock[f] and shock[f+1].

	movq	(%r13, %rbx, 8), %rdx    # shock[f]
	movq	8(%r13, %rbx, 8), %rax   # shock[f+1]
	orq	%rdx, %rax

	cmpq	$0, %r14
	jne	.L_check_shock
	jmp	.L_hllc

.L_check_shock:
	cmpq	$0, %rax
	jne	.L_hlle
	jmp	.L_hllc

	# HLLE solver
.L_hlle:
	movsd	-32(%rbp), %xmm14   # S_L
	movsd	-24(%rbp), %xmm19   # S_R

	# If S_L > 0: F_L
	comisd	%xmm16, %xmm14
	jg	.L_store_FL

	# If S_R < 0: F_R
	comisd	%xmm19, %xmm16
	jl	.L_store_FR

	# Otherwise: (S_R * F_L - S_L * F_R + S_R * S_L * (U_R - U_L)) / (S_R - S_L)
	subsd	%xmm19, %xmm14   # S_R - S_L (denominator)
	movsd	%xmm14, -40(%rbp)  # save denom

	# Component 0:
	movsd	0(%rsp), %xmm18    # F_L[0]
	mulsd	%xmm19, %xmm18     # S_R * F_L[0]
	movsd	40(%rsp), %xmm20
	mulsd	-32(%rbp), %xmm20  # S_L * F_R[0]
	subsd	%xmm20, %xmm18     # S_R*FL - S_L*FR
	movsd	120(%rsp), %xmm20  # U_R[0]
	movsd	80(%rsp), %xmm5    # U_L[0]
	subsd	%xmm5, %xmm20      # U_R - U_L
	mulsd	-32(%rbp), %xmm20  # * S_L
	mulsd	%xmm19, %xmm20     # * S_R
	addsd	%xmm20, %xmm18
	divsd	-40(%rbp), %xmm18
	movsd	%xmm18, 160(%rsp)  # result[0]

	# Component 1:
	movsd	8(%rsp), %xmm18
	mulsd	%xmm19, %xmm18
	movsd	48(%rsp), %xmm20
	mulsd	-32(%rbp), %xmm20
	subsd	%xmm20, %xmm18
	movsd	128(%rsp), %xmm20
	movsd	88(%rsp), %xmm5
	subsd	%xmm5, %xmm20
	mulsd	-32(%rbp), %xmm20
	mulsd	%xmm19, %xmm20
	addsd	%xmm20, %xmm18
	divsd	-40(%rbp), %xmm18
	movsd	%xmm18, 168(%rsp)

	# Component 2:
	movsd	16(%rsp), %xmm18
	mulsd	%xmm19, %xmm18
	movsd	56(%rsp), %xmm20
	mulsd	-32(%rbp), %xmm20
	subsd	%xmm20, %xmm18
	movsd	136(%rsp), %xmm20
	movsd	96(%rsp), %xmm5
	subsd	%xmm5, %xmm20
	mulsd	-32(%rbp), %xmm20
	mulsd	%xmm19, %xmm20
	addsd	%xmm20, %xmm18
	divsd	-40(%rbp), %xmm18
	movsd	%xmm18, 176(%rsp)

	# Component 3:
	movsd	24(%rsp), %xmm18
	mulsd	%xmm19, %xmm18
	movsd	64(%rsp), %xmm20
	mulsd	-32(%rbp), %xmm20
	subsd	%xmm20, %xmm18
	movsd	144(%rsp), %xmm20
	movsd	104(%rsp), %xmm5
	subsd	%xmm5, %xmm20
	mulsd	-32(%rbp), %xmm20
	mulsd	%xmm19, %xmm20
	addsd	%xmm20, %xmm18
	divsd	-40(%rbp), %xmm18
	movsd	%xmm18, 184(%rsp)

	# Component 4:
	movsd	32(%rsp), %xmm18
	mulsd	%xmm19, %xmm18
	movsd	72(%rsp), %xmm20
	mulsd	-32(%rbp), %xmm20
	subsd	%xmm20, %xmm18
	movsd	152(%rsp), %xmm20
	movsd	112(%rsp), %xmm5
	subsd	%xmm5, %xmm20
	mulsd	-32(%rbp), %xmm20
	mulsd	%xmm19, %xmm20
	addsd	%xmm20, %xmm18
	divsd	-40(%rbp), %xmm18
	movsd	%xmm18, 192(%rsp)

	# Store HLLE result
	movslq	%rbx, %rdi
	imulq	$40, %rdi
	addq	%r15, %rdi
	movsd	160(%rsp), 0(%rdi)
	movsd	168(%rsp), 8(%rdi)
	movsd	176(%rsp), 16(%rdi)
	movsd	184(%rsp), 24(%rdi)
	movsd	192(%rsp), 32(%rdi)
	jmp	.L_next_face

.L_store_FL:
	movslq	%rbx, %rdi
	imulq	$40, %rdi
	addq	%r15, %rdi
	movsd	0(%rsp), 0(%rdi)
	movsd	8(%rsp), 8(%rdi)
	movsd	16(%rsp), 16(%rdi)
	movsd	24(%rsp), 24(%rdi)
	movsd	32(%rsp), 32(%rdi)
	jmp	.L_next_face

.L_store_FR:
	movslq	%rbx, %rdi
	imulq	$40, %rdi
	addq	%r15, %rdi
	movsd	40(%rsp), 0(%rdi)
	movsd	48(%rsp), 8(%rdi)
	movsd	56(%rsp), 16(%rdi)
	movsd	64(%rsp), 24(%rdi)
	movsd	72(%rsp), 32(%rdi)
	jmp	.L_next_face

	# HLLC solver
.L_hllc:
	movsd	-32(%rbp), %xmm14   # S_L

	comisd	%xmm16, %xmm14
	jge	.L_store_FL

	# S_L < 0, need q* and U*
	# N_L = S_L - u_L, N_R = S_R - u_R
	movsd	-24(%rbp), %xmm19   # S_R
	subsd	%xmm1, %xmm14       # N_L = S_L - u_L
	movsd	%xmm19, %xmm18
	subsd	%xmm8, %xmm18       # N_R = S_R - u_R

	# denom = rho_R * N_R - rho_L * N_L
	mulsd	%xmm7, %xmm18       # rho_R * N_R
	movsd	%xmm14, %xmm20
	mulsd	%xmm0, %xmm20       # rho_L * N_L
	subsd	%xmm20, %xmm18      # denom

	# q* numerator: rho_R*u_R*N_R - rho_L*u_L*N_L + p_L - p_R
	# rho_R*u_R is F_R[0] on stack at 40(%rsp)
	movsd	40(%rsp), %xmm20     # rho_R * u_R
	mulsd	%xmm19, %xmm20       # Wait, N_R is in xmm18, but we used it. Let's recompute or keep.
	# Actually, we have N_R in xmm18 before overwriting. Let's be careful.
	# Let's recompute N_R for the numerator or save it.

	# Let's save N_L and N_R
	movsd	%xmm14, -48(%rbp)   # N_L
	movsd	%xmm18, -56(%rbp)   # N_R

	# denom
	movsd	-56(%rbp), %xmm18   # N_R
	mulsd	%xmm7, %xmm18
	movsd	-48(%rbp), %xmm20
	mulsd	%xmm0, %xmm20
	subsd	%xmm20, %xmm18
	movsd	%xmm18, -64(%rbp)   # save denom

	# q* numerator
	movsd	40(%rsp), %xmm18     # rho_R * u_R
	mulsd	-56(%rbp), %xmm18    # * N_R
	movsd	0(%rsp), %xmm20      # rho_L * u_L
	mulsd	-48(%rbp), %xmm20    # * N_L
	subsd	%xmm20, %xmm18
	addsd	%xmm4, %xmm18
	subsd	%xmm11, %xmm18

	divsd	-64(%rbp), %xmm18    # q*
	movsd	%xmm18, -72(%rbp)    # save q*

	# p* = rho_L * N_L * (q* - u_L) + p_L
	subsd	%xmm1, %xmm18        # q* - u_L
	movsd	-48(%rbp), %xmm20    # N_L
	mulsd	%xmm18, %xmm20       # N_L * (q* - u_L)
	mulsd	%xmm0, %xmm20        # * rho_L
	addsd	%xmm4, %xmm20        # + p_L
	movsd	%xmm20, -80(%rbp)    # save p*

	# Now compute U*_L and U*_R
	# D_L = S_L - q*, D_R = S_R - q*
	movsd	-32(%rbp), %xmm14    # S_L
	subsd	-72(%rbp), %xmm14    # D_L = S_L - q*
	movsd	-24(%rbp), %xmm19    # S_R
	subsd	-72(%rbp), %xmm19    # D_R = S_R - q*

	# Check if S_R >= 0
	comisd	%xmm16, %xmm19
	jge	.L_compute_hllc_SR

	# S_R < 0, use F_R
	jmp	.L_store_FR

.L_compute_hllc_SR:
	# Compute U*_L
	# U*_L[0] = rho_L * N_L / D_L
	movsd	-48(%rbp), %xmm18
	mulsd	%xmm0, %xmm18
	divsd	%xmm14, %xmm18
	movsd	%xmm18, -88(%rbp)

	# U*_L[1] = U*_L[0] * q*
	mulsd	-72(%rbp), %xmm18
	movsd	%xmm18, -96(%rbp)

	# U*_L[2] = rho_L * v_L * N_L / D_L
	movsd	%xmm2, %xmm20        # v_L
	mulsd	-48(%rbp), %xmm20    # * N_L
	mulsd	%xmm0, %xmm20        # * rho_L
	divsd	%xmm14, %xmm20
	movsd	%xmm20, -104(%rbp)

	# U*_L[3] = rho_L * w_L * N_L / D_L
	movsd	%xmm3, %xmm20
	mulsd	-48(%rbp), %xmm20
	mulsd	%xmm0, %xmm20
	divsd	%xmm14, %xmm20
	movsd	%xmm20, -112(%rbp)

	# U*_L[4] = (E_L * N_L + p* * q* - p_L * u_L) / D_L
	movsd	-16(%rbp), %xmm20    # E_L
	mulsd	-48(%rbp), %xmm20    # * N_L
	movsd	-80(%rbp), %xmm5     # p*
	mulsd	-72(%rbp), %xmm5     # * q*
	addsd	%xmm5, %xmm20
	movsd	%xmm4, %xmm5
	mulsd	%xmm1, %xmm5         # p_L * u_L
	subsd	%xmm5, %xmm20
	divsd	%xmm14, %xmm20
	movsd	%xmm20, -120(%rbp)

	# Now flux = F_L + S_L * (U*_L - U_L)
	# Component 0: F_L[0] + S_L * (U*_L[0] - U_L[0])
	movsd	-88(%rbp), %xmm18    # U*_L[0]
	movsd	80(%rsp), %xmm20     # U_L[0]
	subsd	%xmm20, %xmm18
	mulsd	-32(%rbp), %xmm18    # * S_L
	movsd	0(%rsp), %xmm5
	addsd	%xmm18, %xmm5
	movsd	%xmm5, 160(%rsp)

	# Component 1
	movsd	-96(%rbp), %xmm18
	movsd	88(%rsp), %xmm20
	subsd	%xmm20, %xmm18
	mulsd	-32(%rbp), %xmm18
	movsd	8(%rsp), %xmm5
	addsd	%xmm18, %xmm5
	movsd	%xmm5, 168(%rsp)

	# Component 2
	movsd	-104(%rbp), %xmm18
	movsd	96(%rsp), %xmm20
	subsd	%xmm20, %xmm18
	mulsd	-32(%rbp), %xmm18
	movsd	16(%rsp), %xmm5
	addsd	%xmm18, %xmm5
	movsd	%xmm5, 176(%rsp)

	# Component 3
	movsd	-112(%rbp), %xmm18
	movsd	104(%rsp), %xmm20
	subsd	%xmm20, %xmm18
	mulsd	-32(%rbp), %xmm18
	movsd	24(%rsp), %xmm5
	addsd	%xmm18, %xmm5
	movsd	%xmm5, 184(%rsp)

	# Component 4
	movsd	-120(%rbp), %xmm18
	movsd	112(%rsp), %xmm20
	subsd	%xmm20, %xmm18
	mulsd	-32(%rbp), %xmm18
	movsd	32(%rsp), %xmm5
	addsd	%xmm18, %xmm5
	movsd	%xmm5, 192(%rsp)

	# Store result
	movslq	%rbx, %rdi
	imulq	$40, %rdi
	addq	%r15, %rdi
	movsd	160(%rsp), 0(%rdi)
	movsd	168(%rsp), 8(%rdi)
	movsd	176(%rsp), 16(%rdi)
	movsd	184(%rsp), 24(%rdi)
	movsd	192(%rsp), 32(%rdi)
	jmp	.L_next_face

.L_zero_flux:
	movslq	%rbx, %rdi
	imulq	$40, %rdi
	addq	%r15, %rdi
	movsd	%xmm16, 0(%rdi)
	movsd	%xmm16, 8(%rdi)
	movsd	%xmm16, 16(%rdi)
	movsd	%xmm16, 24(%rdi)
	movsd	%xmm16, 32(%rdi)
	jmp	.L_next_face

.L_next_face:
	addq	$1, %rbx
	cmpq	%r10, %rbx
	jle	.L_loop

	leave
	popq	%rbx
	popq	%r10
	popq	%r11
	popq	%r12
	popq	%r13
	popq	%r14
	popq	%r15
	ret

	.size spark_riemann, .-spark_riemann

	.section .note.GNU-stack,"",@progbits
