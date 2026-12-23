# spark_rkupdate - RK update for spark hydrodynamics
# x86-64, GNU assembler, AT&T syntax, System V ABI

	.text
	.globl spark_rkupdate
	.type spark_rkupdate, @function
	.size spark_rkupdate, .-spark_rkupdate

spark_rkupdate:
	# Arguments:
	# %rdi = n
	# %rsi = s0
	# %rdx = s
	# %rcx = flux
	# %xmm0 = dt
	# %xmm1 = dx
	# %xmm2 = c1
	# %xmm3 = c2
	# %xmm4 = c3
	# %xmm5 = smalldens
	# %xmm6 = smalle

	# Save registers we'll use
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	subq	$64, %rsp
	leaq	(%rsp), %rbp

	# Save scalar double arguments to stack (local area at %rbp)
	# dt at 0(%rbp), dx at 8(%rbp), c1 at 16(%rbp), c2 at 24(%rbp),
	# c3 at 32(%rbp), smalldens at 40(%rbp), smalle at 48(%rbp)
	movsd	%xmm0, 0(%rbp)
	movsd	%xmm1, 8(%rbp)
	movsd	%xmm2, 16(%rbp)
	movsd	%xmm3, 24(%rbp)
	movsd	%xmm4, 32(%rbp)
	movsd	%xmm5, 40(%rbp)
	movsd	%xmm6, 48(%rbp)

	# Save pointers and n in callee-saved registers
	movq	%rdi, %r15       # n
	movq	%rsi, %r12       # s0
	movq	%rdx, %r13       # s
	movq	%rcx, %r14       # flux

	# Precompute factor = c3 * dt / dx
	# factor = (c3 / dx) * dt
	movsd	32(%rbp), %xmm0    # c3
	divsd	8(%rbp), %xmm0     # c3 / dx
	mulsd	0(%rbp), %xmm0     # (c3/dx) * dt
	movsd	%xmm0, 56(%rbp)    # save factor at 56(%rbp)

	# If n == 0, nothing to do
	testq	%r15, %r15
	jz	.Lend

	# Loop: for i = 0 to n-1
	movq	$0, %rbx
.Lloop:
	cmpq	%r15, %rbx
	jge	.Lend

	# Compute pointers for cell i
	# s0 cell i: r12 + 48*i
	# s  cell i: r13 + 48*i
	movq	%rbx, %rax
	imulq	$48, %rax
	leaq	(%r12, %rax), %r9     # r9 = s0 + 48*i
	leaq	(%r13, %rax), %r10    # r10 = s + 48*i

	# flux face i (left):  r14 + 40*i
	# flux face i+1 (right): r14 + 40*(i+1)
	movq	%rbx, %rax
	imulq	$40, %rax
	leaq	(%r14, %rax), %r8     # r8 = flux + 40*i (left face)
	leaq	40(%r14, %rax), %rcx  # rcx = flux + 40*(i+1) (right face)

	# Load all s0 values for cell i
	movsd	0(%r9),  %xmm0     # s0_rho
	movsd	8(%r9),  %xmm1     # s0_u
	movsd	16(%r9), %xmm2     # s0_v
	movsd	24(%r9), %xmm3     # s0_w
	movsd	32(%r9), %xmm4     # s0_e

	# Load all s values for cell i (indices 0-4, skip internal energy)
	movsd	0(%r10),  %xmm5    # s_rho
	movsd	8(%r10),  %xmm6    # s_u
	movsd	16(%r10), %xmm7    # s_v
	movsd	24(%r10), %xmm8    # s_w
	movsd	32(%r10), %xmm9    # s_e

	# Now compute each of the 5 conserved quantities.
	# For component j:
	#   s0_cons[j] = s0_rho * s0_var[j]  (for j=0, s0_cons[0] = s0_rho)
	#   s_cons[j]  = s_rho * s_var[j]    (for j=0, s_cons[0] = s_rho)
	#   new_cons[j] = c1*s0_cons[j] + c2*s_cons[j] - factor*(fluxR[j] - fluxL[j])

	# Component 0: mass (rho)
	# s0_cons[0] = s0_rho (xmm0)
	# s_cons[0] = s_rho (xmm5)
	movsd	16(%rbp), %xmm10   # c1
	mulsd	%xmm0, %xmm10      # c1 * s0_rho
	movsd	24(%rbp), %xmm11   # c2
	mulsd	%xmm5, %xmm11      # c2 * s_rho
	addsd	%xmm10, %xmm11     # partial
	movsd	0(%rcx), %xmm10    # right[0]
	movsd	0(%r8), %xmm12     # left[0]
	subsd	%xmm12, %xmm10     # right - left
	mulsd	56(%rbp), %xmm10   # factor * diff
	subsd	%xmm10, %xmm11     # new_rho_unclamped
	movsd	40(%rbp), %xmm10   # smalldens
	comisd	%xmm10, %xmm11
	jge	.Lnr_ok
	movsd	%xmm10, %xmm11
.Lnr_ok:
	# xmm11 = new_rho
	movsd	%xmm11, 0(%r10)    # store s[0] = new_rho

	# Component 1: x-momentum
	# s0_cons[1] = s0_rho * s0_u = xmm0 * xmm1
	# s_cons[1] = s_rho * s_u = xmm5 * xmm6
	movsd	%xmm0, %xmm10
	mulsd	%xmm1, %xmm10      # s0_rho_u
	movsd	16(%rbp), %xmm11
	mulsd	%xmm10, %xmm11     # c1 * s0_rho_u
	movsd	%xmm5, %xmm10
	mulsd	%xmm6, %xmm10      # s_rho_u
	movsd	24(%rbp), %xmm12
	mulsd	%xmm10, %xmm12     # c2 * s_rho_u
	addsd	%xmm11, %xmm12
	movsd	8(%rcx), %xmm10    # right[1]
	movsd	8(%r8), %xmm11     # left[1]
	subsd	%xmm11, %xmm10     # diff
	mulsd	56(%rbp), %xmm10   # factor * diff
	subsd	%xmm10, %xmm12     # new_momx_conserved
	movsd	%xmm12, 8(%r10)    # temp store momentum

	# Component 2: y-momentum
	# s0_cons[2] = s0_rho * s0_v = xmm0 * xmm2
	# s_cons[2] = s_rho * s_v = xmm5 * xmm7
	movsd	%xmm0, %xmm10
	mulsd	%xmm2, %xmm10      # s0_rho_v
	movsd	16(%rbp), %xmm11
	mulsd	%xmm10, %xmm11     # c1 * s0_rho_v
	movsd	%xmm5, %xmm10
	mulsd	%xmm7, %xmm10      # s_rho_v
	movsd	24(%rbp), %xmm12
	mulsd	%xmm10, %xmm12     # c2 * s_rho_v
	addsd	%xmm11, %xmm12
	movsd	16(%rcx), %xmm10   # right[2]
	movsd	16(%r8), %xmm11    # left[2]
	subsd	%xmm11, %xmm10     # diff
	mulsd	56(%rbp), %xmm10   # factor * diff
	subsd	%xmm10, %xmm12     # new_momv_conserved
	movsd	%xmm12, 16(%r10)   # temp store momentum

	# Component 3: z-momentum
	# s0_cons[3] = s0_rho * s0_w = xmm0 * xmm3
	# s_cons[3] = s_rho * s_w = xmm5 * xmm8
	movsd	%xmm0, %xmm10
	mulsd	%xmm3, %xmm10      # s0_rho_w
	movsd	16(%rbp), %xmm11
	mulsd	%xmm10, %xmm11     # c1 * s0_rho_w
	movsd	%xmm5, %xmm10
	mulsd	%xmm8, %xmm10      # s_rho_w
	movsd	24(%rbp), %xmm12
	mulsd	%xmm10, %xmm12     # c2 * s_rho_w
	addsd	%xmm11, %xmm12
	movsd	24(%rcx), %xmm10   # right[3]
	movsd	24(%r8), %xmm11    # left[3]
	subsd	%xmm11, %xmm10     # diff
	mulsd	56(%rbp), %xmm10   # factor * diff
	subsd	%xmm10, %xmm12     # new_momw_conserved
	movsd	%xmm12, 24(%r10)   # temp store momentum

	# Component 4: energy
	# s0_cons[4] = s0_rho * s0_e = xmm0 * xmm4
	# s_cons[4] = s_rho * s_e = xmm5 * xmm9
	movsd	%xmm0, %xmm10
	mulsd	%xmm4, %xmm10      # s0_rho_e
	movsd	16(%rbp), %xmm11
	mulsd	%xmm10, %xmm11     # c1 * s0_rho_e
	movsd	%xmm5, %xmm10
	mulsd	%xmm9, %xmm10      # s_rho_e
	movsd	24(%rbp), %xmm12
	mulsd	%xmm10, %xmm12     # c2 * s_rho_e
	addsd	%xmm11, %xmm12
	movsd	32(%rcx), %xmm10   # right[4]
	movsd	32(%r8), %xmm11    # left[4]
	subsd	%xmm11, %xmm10     # diff
	mulsd	56(%rbp), %xmm10   # factor * diff
	subsd	%xmm10, %xmm12     # new_energy_conserved

	# Now convert conserved quantities to primitive variables.
	# new_rho is already in s[0] and in xmm11 from the clamp.
	# Let me reload new_rho to be safe.
	movsd	0(%r10), %xmm11    # new_rho

	# new_u = new_momx / new_rho
	movsd	8(%r10), %xmm10
	divsd	%xmm11, %xmm10
	movsd	%xmm10, 8(%r10)    # store s[1] = new_u

	# new_v = new_momv / new_rho
	movsd	16(%r10), %xmm10
	divsd	%xmm11, %xmm10
	movsd	%xmm10, 16(%r10)   # store s[2] = new_v

	# new_w = new_momw / new_rho
	movsd	24(%r10), %xmm10
	divsd	%xmm11, %xmm10
	movsd	%xmm10, 24(%r10)   # store s[3] = new_w

	# new_e_total = new_energy / new_rho
	divsd	%xmm11, %xmm12     # xmm12 = new_energy / new_rho
	movsd	%xmm12, 32(%r10)   # store s[4] = new_e_total

	# new_e_int = max(new_e_total - 0.5*(u^2+v^2+w^2), smalle)
	# Load velocities
	movsd	8(%r10),  %xmm10   # new_u
	movsd	16(%r10), %xmm13   # new_v
	movsd	24(%r10), %xmm14   # new_w

	# Compute u^2 + v^2 + w^2
	mulsd	%xmm10, %xmm10     # u^2
	mulsd	%xmm13, %xmm13     # v^2
	addsd	%xmm13, %xmm10     # u^2 + v^2
	mulsd	%xmm14, %xmm14     # w^2
	addsd	%xmm14, %xmm10     # u^2 + v^2 + w^2

	# Multiply by 0.5: use a constant stored on stack
	# 0.5 = 0x3FE0000000000000
	movq	$0x3FE0000000000000, 8(%rsp)
	movsd	8(%rsp), %xmm13    # 0.5
	mulsd	%xmm10, %xmm13     # 0.5 * (u^2+v^2+w^2)

	# new_e_int = new_e_total - 0.5*(u^2+v^2+w^2)
	subsd	%xmm13, %xmm12     # new_e_total - 0.5*ke

	# Clamp to smalle
	movsd	48(%rbp), %xmm13   # smalle
	comisd	%xmm13, %xmm12
	jge	.Lei_ok
	movsd	%xmm13, %xmm12
.Lei_ok:
	movsd	%xmm12, 40(%r10)   # store s[5] = new_e_int

	# Next iteration
	incl	%rbx
	jmp	.Lloop

.Lend:
	addq	$64, %rsp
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

	.section .rodata
	.align 8
.Lconst_half:
	.quad	0x3FE0000000000000

	.previous
