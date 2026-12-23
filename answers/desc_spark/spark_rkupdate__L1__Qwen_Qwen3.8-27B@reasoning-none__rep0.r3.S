	.text
	.globl spark_rkupdate
	.type spark_rkupdate, @function

spark_rkupdate:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	pushq	%r8
	pushq	%r9
	subq	$16, %rsp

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

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = s0
	movq	%rdx, %r14		# r14 = s
	movq	%rcx, %r15		# r15 = flux

	# Precompute factor = -(dt/dx)
	movsd	%xmm0, %xmm7		# xmm7 = dt
	divsd	%xmm1, %xmm7		# xmm7 = dt/dx
	movq	$0x8000000000000000, %rax
	movq	%rax, %xmm1
	xorpd	%xmm1, %xmm7		# xmm7 = -(dt/dx)

	# Load constants
	movsd	%xmm2, %xmm8		# xmm8 = c1
	movsd	%xmm3, %xmm9		# xmm9 = c2
	movsd	%xmm4, %xmm10		# xmm10 = c3
	movsd	%xmm5, %xmm11		# xmm11 = smalldens
	movsd	%xmm6, %xmm12		# xmm12 = smalle

	testq	%r12, %r12
	je	.Ldone

	movq	$0, %r10			# r10 = i

.Lloop:
	# Offsets
	movq	%r10, %rax
	imulq	$48, %rax		# rax = 48*i
	addq	%r13, %rax		# rax = s0 + 48*i
	movq	%r10, %rbx
	imulq	$48, %rbx		# rbx = 48*i
	addq	%r14, %rbx		# rbx = s + 48*i
	movq	%r10, %r8
	imulq	$40, %r8		# r8 = 40*i
	addq	%r15, %r8		# r8 = flux + 40*i

	# Load s0 values
	movsd	(%rax), %xmm6		# rho0
	movsd	8(%rax), %xmm5		# vx0
	movsd	16(%rax), %xmm4		# vy0
	movsd	24(%rax), %xmm3		# vz0
	movsd	32(%rax), %xmm2		# E0

	# Load s values
	movsd	(%rbx), %xmm0		# rho
	movsd	8(%rbx), %xmm1		# vx
	movsd	16(%rbx), %xmm7		# vy
	movsd	24(%rbx), %xmm8		# vz
	movsd	32(%rbx), %xmm9		# E

	# Compute U0 components
	# U0[0] = rho0 (already in xmm6)
	# U0[1] = rho0 * vx0
	movsd	(%rax), %xmm10
	mulsd	8(%rax), %xmm10		# U0[1] = rho0 * vx0
	# U0[2] = rho0 * vy0
	movsd	(%rax), %xmm11
	mulsd	16(%rax), %xmm11		# U0[2] = rho0 * vy0
	# U0[3] = rho0 * vz0
	movsd	(%rax), %xmm12
	mulsd	24(%rax), %xmm12		# U0[3] = rho0 * vz0
	# U0[4] = rho0 * E0
	movsd	(%rax), %xmm13
	mulsd	32(%rax), %xmm13		# U0[4] = rho0 * E0

	# Compute Us components
	# Us[0] = rho (already in xmm0)
	# Us[1] = rho * vx
	movsd	(%rbx), %xmm14
	mulsd	8(%rbx), %xmm14		# Us[1] = rho * vx
	# Us[2] = rho * vy
	movsd	(%rbx), %xmm15
	mulsd	16(%rbx), %xmm15		# Us[2] = rho * vy
	# Us[3] = rho * vz
	movsd	(%rbx), %xmm0
	mulsd	24(%rbx), %xmm0		# Us[3] = rho * vz
	# Us[4] = rho * E
	movsd	(%rbx), %xmm1
	mulsd	32(%rbx), %xmm1		# Us[4] = rho * E

	# Load flux[i] and flux[i+1]
	# flux[i] is at r8, flux[i+1] is at r8+40
	movsd	(%r8), %xmm2		# flux[i][0] (mass)
	movsd	8(%r8), %xmm3		# flux[i][1] (x-momentum)
	movsd	16(%r8), %xmm4		# flux[i][2] (y-momentum)
	movsd	24(%r8), %xmm5		# flux[i][3] (z-momentum)
	movsd	32(%r8), %xmm6		# flux[i][4] (energy)
	movsd	40(%r8), %xmm7		# flux[i+1][0] (mass)
	movsd	48(%r8), %xmm8		# flux[i+1][1] (x-momentum)
	movsd	56(%r8), %xmm9		# flux[i+1][2] (y-momentum)
	movsd	64(%r8), %xmm10		# flux[i+1][3] (z-momentum)
	movsd	72(%r8), %xmm11		# flux[i+1][4] (energy)

	# W[0] = c1*U0[0] + c2*Us[0] + c3 * factor * (flux[i+1][0] - flux[i][0])
	# U0[0] = rho0, Us[0] = rho
	movsd	(%rax), %xmm0		# U0[0] = rho0
	mulsd	%xmm8, %xmm0		# c1 * rho0
	movsd	(%rbx), %xmm1		# Us[0] = rho
	mulsd	%xmm9, %xmm1		# c2 * rho
	addsd	%xmm0, %xmm1		# c1*rho0 + c2*rho
	movsd	40(%r8), %xmm0		# flux[i+1][0]
	movsd	(%r8), %xmm2
	subsd	%xmm2, %xmm0		# flux[i+1][0] - flux[i][0]
	mulsd	%xmm7, %xmm0		# factor * diff
	mulsd	%xmm10, %xmm0		# c3 * factor * diff
	addsd	%xmm0, %xmm1		# W[0]
	movapd	%xmm1, %xmm0		# save W[0]

	# W[1] = c1*U0[1] + c2*Us[1] + c3 * factor * (flux[i+1][1] - flux[i][1])
	movsd	(%rax), %xmm1
	mulsd	8(%rax), %xmm1		# U0[1] = rho0 * vx0
	mulsd	%xmm8, %xmm1		# c1 * U0[1]
	movsd	(%rbx), %xmm2
	mulsd	8(%rbx), %xmm2		# Us[1] = rho * vx
	mulsd	%xmm9, %xmm2		# c2 * Us[1]
	addsd	%xmm1, %xmm2		# c1*U0[1] + c2*Us[1]
	movsd	48(%r8), %xmm1		# flux[i+1][1]
	movsd	8(%r8), %xmm3
	subsd	%xmm3, %xmm1		# diff
	mulsd	%xmm7, %xmm1		# factor * diff
	mulsd	%xmm10, %xmm1		# c3 * factor * diff
	addsd	%xmm1, %xmm2		# W[1]
	movapd	%xmm2, %xmm1		# save W[1]

	# W[2] = c1*U0[2] + c2*Us[2] + c3 * factor * (flux[i+1][2] - flux[i][2])
	movsd	(%rax), %xmm2
	mulsd	16(%rax), %xmm2		# U0[2] = rho0 * vy0
	mulsd	%xmm8, %xmm2		# c1 * U0[2]
	movsd	(%rbx), %xmm3
	mulsd	16(%rbx), %xmm3		# Us[2] = rho * vy
	mulsd	%xmm9, %xmm3		# c2 * Us[2]
	addsd	%xmm2, %xmm3		# c1*U0[2] + c2*Us[2]
	movsd	56(%r8), %xmm2		# flux[i+1][2]
	movsd	16(%r8), %xmm4
	subsd	%xmm4, %xmm2		# diff
	mulsd	%xmm7, %xmm2		# factor * diff
	mulsd	%xmm10, %xmm2		# c3 * factor * diff
	addsd	%xmm2, %xmm3		# W[2]
	movapd	%xmm3, %xmm2		# save W[2]

	# W[3] = c1*U0[3] + c2*Us[3] + c3 * factor * (flux[i+1][3] - flux[i][3])
	movsd	(%rax), %xmm3
	mulsd	24(%rax), %xmm3		# U0[3] = rho0 * vz0
	mulsd	%xmm8, %xmm3		# c1 * U0[3]
	movsd	(%rbx), %xmm4
	mulsd	24(%rbx), %xmm4		# Us[3] = rho * vz
	mulsd	%xmm9, %xmm4		# c2 * Us[3]
	addsd	%xmm3, %xmm4		# c1*U0[3] + c2*Us[3]
	movsd	64(%r8), %xmm3		# flux[i+1][3]
	movsd	24(%r8), %xmm5
	subsd	%xmm5, %xmm3		# diff
	mulsd	%xmm7, %xmm3		# factor * diff
	mulsd	%xmm10, %xmm3		# c3 * factor * diff
	addsd	%xmm3, %xmm4		# W[3]
	movapd	%xmm4, %xmm3		# save W[3]

	# W[4] = c1*U0[4] + c2*Us[4] + c3 * factor * (flux[i+1][4] - flux[i][4])
	movsd	(%rax), %xmm4
	mulsd	32(%rax), %xmm4		# U0[4] = rho0 * E0
	mulsd	%xmm8, %xmm4		# c1 * U0[4]
	movsd	(%rbx), %xmm5
	mulsd	32(%rbx), %xmm5		# Us[4] = rho * E
	mulsd	%xmm9, %xmm5		# c2 * Us[4]
	addsd	%xmm4, %xmm5		# c1*U0[4] + c2*Us[4]
	movsd	72(%r8), %xmm4		# flux[i+1][4]
	movsd	32(%r8), %xmm6
	subsd	%xmm6, %xmm4		# diff
	mulsd	%xmm7, %xmm4		# factor * diff
	mulsd	%xmm10, %xmm4		# c3 * factor * diff
	addsd	%xmm4, %xmm5		# W[4]
	movapd	%xmm5, %xmm4		# save W[4]

	# rho' = max(W[0], smalldens)
	movapd	%xmm0, %xmm5
	maxsd	%xmm11, %xmm5		# xmm5 = rho'

	# vx' = W[1]/rho'
	movapd	%xmm1, %xmm0
	divsd	%xmm5, %xmm0		# xmm0 = vx'

	# vy' = W[2]/rho'
	movapd	%xmm2, %xmm1
	divsd	%xmm5, %xmm1		# xmm1 = vy'

	# vz' = W[3]/rho'
	movapd	%xmm3, %xmm2
	divsd	%xmm5, %xmm2		# xmm2 = vz'

	# E' = max(W[4]/rho', smalle)
	movapd	%xmm4, %xmm3
	divsd	%xmm5, %xmm3		# W[4]/rho'
	maxsd	%xmm12, %xmm3		# xmm3 = E'

	# Store rho'
	movsd	%xmm5, (%rbx)		# s[6*i+0]

	# Store vx'
	movsd	%xmm0, 8(%rbx)		# s[6*i+1]

	# Store vy'
	movsd	%xmm1, 16(%rbx)		# s[6*i+2]

	# Store vz'
	movsd	%xmm2, 24(%rbx)		# s[6*i+3]

	# Store E'
	movsd	%xmm3, 32(%rbx)		# s[6*i+4]

	# Compute kinetic energy: 0.5*(vx'^2 + vy'^2 + vz'^2)
	movapd	%xmm0, %xmm4
	mulsd	%xmm0, %xmm4		# vx'^2
	movapd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5		# vy'^2
	movapd	%xmm2, %xmm6
	mulsd	%xmm2, %xmm6		# vz'^2
	addsd	%xmm5, %xmm4		# vx'^2 + vy'^2
	addsd	%xmm6, %xmm4		# vx'^2 + vy'^2 + vz'^2
	movq	$0x3FEFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm5
	mulsd	%xmm5, %xmm4		# 0.5 * kinetic

	# e' = max(E' - kinetic, smalle)
	subsd	%xmm4, %xmm3		# E' - kinetic
	maxsd	%xmm12, %xmm3		# e'
	movsd	%xmm3, 40(%rbx)		# s[6*i+5]

	# Increment and loop
	addq	$1, %r10
	cmpq	%r12, %r10
	jl	.Lloop

.Ldone:
	addq	$16, %rsp
	popq	%r9
	popq	%r8
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_rkupdate, .-spark_rkupdate
