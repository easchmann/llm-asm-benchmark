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

	# Load densities
	movsd	(%rax), %xmm6		# rho0
	movsd	(%rbx), %xmm5		# rho

	# W[0] = c1*rho0 + c2*rho + c3*factor*(flux[i+1][0]-flux[i][0])
	movapd	%xmm6, %xmm0
	mulsd	%xmm8, %xmm0		# c1*rho0
	movapd	%xmm5, %xmm1
	mulsd	%xmm9, %xmm1		# c2*rho
	addsd	%xmm0, %xmm1		# c1*rho0 + c2*rho
	movsd	(%r8), %xmm0
	movsd	40(%r8), %xmm2
	subsd	%xmm0, %xmm2		# flux[i+1][0] - flux[i][0]
	mulsd	%xmm7, %xmm2		# factor * (flux diff)
	mulsd	%xmm10, %xmm2		# c3 * factor * (flux diff)
	addsd	%xmm2, %xmm1		# W[0]
	movapd	%xmm1, %xmm0		# save W[0] in xmm0

	# W[1] = c1*rho0*vx0 + c2*rho*vx + c3*factor*(flux[i+1][1]-flux[i][1])
	movsd	8(%rax), %xmm1
	mulsd	%xmm6, %xmm1		# rho0*vx0
	mulsd	%xmm8, %xmm1		# c1*rho0*vx0
	movsd	8(%rbx), %xmm2
	mulsd	%xmm5, %xmm2		# rho*vx
	mulsd	%xmm9, %xmm2		# c2*rho*vx
	addsd	%xmm1, %xmm2		# c1*rho0*vx0 + c2*rho*vx
	movsd	8(%r8), %xmm1
	movsd	48(%r8), %xmm3
	subsd	%xmm1, %xmm3		# flux[i+1][1] - flux[i][1]
	mulsd	%xmm7, %xmm3		# factor * diff
	mulsd	%xmm10, %xmm3		# c3 * factor * diff
	addsd	%xmm3, %xmm2		# W[1]
	movapd	%xmm2, %xmm1		# save W[1] in xmm1

	# W[2] = c1*rho0*vy0 + c2*rho*vy + c3*factor*(flux[i+1][2]-flux[i][2])
	movsd	16(%rax), %xmm2
	mulsd	%xmm6, %xmm2		# rho0*vy0
	mulsd	%xmm8, %xmm2		# c1*rho0*vy0
	movsd	16(%rbx), %xmm3
	mulsd	%xmm5, %xmm3		# rho*vy
	mulsd	%xmm9, %xmm3		# c2*rho*vy
	addsd	%xmm2, %xmm3		# c1*rho0*vy0 + c2*rho*vy
	movsd	16(%r8), %xmm2
	movsd	56(%r8), %xmm4
	subsd	%xmm2, %xmm4		# flux[i+1][2] - flux[i][2]
	mulsd	%xmm7, %xmm4		# factor * diff
	mulsd	%xmm10, %xmm4		# c3 * factor * diff
	addsd	%xmm4, %xmm3		# W[2]
	movapd	%xmm3, %xmm2		# save W[2] in xmm2

	# W[3] = c1*rho0*vz0 + c2*rho*vz + c3*factor*(flux[i+1][3]-flux[i][3])
	movsd	24(%rax), %xmm3
	mulsd	%xmm6, %xmm3		# rho0*vz0
	mulsd	%xmm8, %xmm3		# c1*rho0*vz0
	movsd	24(%rbx), %xmm4
	mulsd	%xmm5, %xmm4		# rho*vz
	mulsd	%xmm9, %xmm4		# c2*rho*vz
	addsd	%xmm3, %xmm4		# c1*rho0*vz0 + c2*rho*vz
	movsd	24(%r8), %xmm3
	movsd	64(%r8), %xmm6
	subsd	%xmm3, %xmm6		# flux[i+1][3] - flux[i][3]
	mulsd	%xmm7, %xmm6		# factor * diff
	mulsd	%xmm10, %xmm6		# c3 * factor * diff
	addsd	%xmm6, %xmm4		# W[3]
	movapd	%xmm4, %xmm3		# save W[3] in xmm3

	# W[4] = c1*rho0*E0 + c2*rho*E + c3*factor*(flux[i+1][4]-flux[i][4])
	movsd	32(%rax), %xmm4
	mulsd	%xmm6, %xmm4		# rho0*E0
	mulsd	%xmm8, %xmm4		# c1*rho0*E0
	movsd	32(%rbx), %xmm5
	mulsd	%xmm6, %xmm5		# rho*E
	mulsd	%xmm9, %xmm5		# c2*rho*E
	addsd	%xmm4, %xmm5		# c1*rho0*E0 + c2*rho*E
	movsd	32(%r8), %xmm4
	movsd	72(%r8), %xmm6
	subsd	%xmm4, %xmm6		# flux[i+1][4] - flux[i][4]
	mulsd	%xmm7, %xmm6		# factor * diff
	mulsd	%xmm10, %xmm6		# c3 * factor * diff
	addsd	%xmm6, %xmm5		# W[4]
	movapd	%xmm5, %xmm4		# save W[4] in xmm4

	# rho' = max(W[0], smalldens)
	movapd	%xmm0, %xmm6
	maxsd	%xmm11, %xmm6		# xmm6 = rho'

	# vx' = W[1]/rho'
	movapd	%xmm1, %xmm0
	divsd	%xmm6, %xmm0		# xmm0 = vx'

	# vy' = W[2]/rho'
	movapd	%xmm2, %xmm1
	divsd	%xmm6, %xmm1		# xmm1 = vy'

	# vz' = W[3]/rho'
	movapd	%xmm3, %xmm2
	divsd	%xmm6, %xmm2		# xmm2 = vz'

	# E' = max(W[4]/rho', smalle)
	movapd	%xmm4, %xmm3
	divsd	%xmm6, %xmm3		# W[4]/rho'
	maxsd	%xmm12, %xmm3		# xmm3 = E'

	# Store rho'
	movsd	%xmm6, (%rbx)		# s[6*i+0]

	# Store vx'
	movsd	%xmm0, 8(%rbx)		# s[6*i+1]

	# Store vy'
	movsd	%xmm1, 16(%rbx)		# s[6*i+2]

	# Store vz'
	movsd	%xmm2, 24(%rbx)		# s[6*i+3]

	# Store E'
	movsd	%xmm3, 32(%rbx)		# s[6*i+4]

	# Compute kinetic energy: 0.5*(vx'^2 + vy'^2 + vz'^2)
	movapd	%xmm0, %xmm5
	mulsd	%xmm0, %xmm5		# vx'^2
	movapd	%xmm1, %xmm6
	mulsd	%xmm1, %xmm6		# vy'^2
	movapd	%xmm2, %xmm0
	mulsd	%xmm2, %xmm0		# vz'^2
	addsd	%xmm6, %xmm5		# vx'^2 + vy'^2
	addsd	%xmm0, %xmm5		# vx'^2 + vy'^2 + vz'^2
	movq	$0x3FEFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm6
	mulsd	%xmm6, %xmm5		# 0.5 * kinetic

	# e' = max(E' - kinetic, smalle)
	subsd	%xmm5, %xmm3		# E' - kinetic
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
