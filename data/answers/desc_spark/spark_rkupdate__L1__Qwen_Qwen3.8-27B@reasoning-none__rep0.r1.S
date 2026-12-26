	.text
	.globl spark_rkupdate
	.type spark_rkupdate, @function

spark_rkupdate:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp

	# Save arguments
	# rdi=n, rsi=s0, rdx=s, rcx=flux
	# xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle

	movq	%rdi, -8(%rbp)
	movq	%rsi, -16(%rbp)
	movq	%rdx, -24(%rbp)
	movq	%rcx, -32(%rbp)
	movsd	%xmm0, -40(%rbp)
	movsd	%xmm1, -48(%rbp)
	movsd	%xmm2, -56(%rbp)
	movsd	%xmm3, -64(%rbp)
	movsd	%xmm4, -72(%rbp)
	movsd	%xmm5, -80(%rbp)
	movsd	%xmm6, -88(%rbp)

	# Check if n <= 0
	movq	-8(%rbp), %rax
	testq	%rax, %rax
	je	.Ldone

	# Precompute factor = -(dt/dx)
	movsd	-40(%rbp), %xmm0
	movsd	-48(%rbp), %xmm1
	divsd	%xmm1, %xmm0
	movq	$0x8000000000000000, %rax
	movq	%rax, %xmm1
	xorpd	%xmm1, %xmm0		# xmm0 = factor = -(dt/dx)
	movsd	%xmm0, -96(%rbp)	# save factor on stack

	# Load constants into registers for repeated use
	movsd	-56(%rbp), %xmm1		# c1
	movsd	-64(%rbp), %xmm2		# c2
	movsd	-72(%rbp), %xmm3		# c3
	movsd	-80(%rbp), %xmm4		# smalldens
	movsd	-88(%rbp), %xmm5		# smalle

	# Loop: i from 0 to n-1
	movq	$0, %r12

.Lloop:
	# Compute offsets
	movq	%r12, %rbx
	imulq	$48, %rbx
	movq	-16(%rbp), %r13
	addq	%rbx, %r13		# r13 = s0 + 48*i

	movq	%r12, %rbx
	imulq	$48, %rbx
	movq	-24(%rbp), %r14
	addq	%rbx, %r14		# r14 = s + 48*i

	movq	%r12, %rbx
	imulq	$40, %rbx
	movq	-32(%rbp), %r15
	addq	%rbx, %r15		# r15 = flux + 40*i

	# Load rho0 and rho
	movsd	(%r13), %xmm6		# rho0
	movsd	(%r14), %xmm7		# rho

	# W[0] = c1*rho0 + c2*rho + c3*factor*(flux[i+1][0]-flux[i][0])
	movapd	%xmm6, %xmm11
	mulsd	%xmm1, %xmm11		# c1*rho0
	movapd	%xmm7, %xmm12
	mulsd	%xmm2, %xmm12		# c2*rho
	addsd	%xmm11, %xmm12
	movsd	(%r15), %xmm11
	movsd	40(%r15), %xmm13
	subsd	%xmm11, %xmm13
	movsd	-96(%rbp), %xmm11
	mulsd	%xmm13, %xmm11
	mulsd	%xmm3, %xmm11
	addsd	%xmm11, %xmm12		# xmm12 = W[0]
	movapd	%xmm12, %xmm6		# save W[0]

	# W[1] = c1*rho0*vx0 + c2*rho*vx + c3*factor*(flux[i+1][1]-flux[i][1])
	movapd	%xmm6, %xmm11
	movsd	8(%r13), %xmm12
	mulsd	%xmm11, %xmm12
	mulsd	%xmm1, %xmm12
	movapd	%xmm7, %xmm13
	movsd	8(%r14), %xmm0
	mulsd	%xmm13, %xmm0
	mulsd	%xmm2, %xmm0
	addsd	%xmm12, %xmm0
	movsd	8(%r15), %xmm11
	movsd	48(%r15), %xmm12
	subsd	%xmm11, %xmm12
	movsd	-96(%rbp), %xmm13
	mulsd	%xmm12, %xmm13
	mulsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm0		# xmm0 = W[1]
	movapd	%xmm0, %xmm8		# save W[1]

	# W[2] = c1*rho0*vy0 + c2*rho*vy + c3*factor*(flux[i+1][2]-flux[i][2])
	movapd	%xmm6, %xmm11
	movsd	16(%r13), %xmm12
	mulsd	%xmm11, %xmm12
	mulsd	%xmm1, %xmm12
	movapd	%xmm7, %xmm13
	movsd	16(%r14), %xmm0
	mulsd	%xmm13, %xmm0
	mulsd	%xmm2, %xmm0
	addsd	%xmm12, %xmm0
	movsd	16(%r15), %xmm11
	movsd	56(%r15), %xmm12
	subsd	%xmm11, %xmm12
	movsd	-96(%rbp), %xmm13
	mulsd	%xmm12, %xmm13
	mulsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm0		# xmm0 = W[2]
	movapd	%xmm0, %xmm9		# save W[2]

	# W[3] = c1*rho0*vz0 + c2*rho*vz + c3*factor*(flux[i+1][3]-flux[i][3])
	movapd	%xmm6, %xmm11
	movsd	24(%r13), %xmm12
	mulsd	%xmm11, %xmm12
	mulsd	%xmm1, %xmm12
	movapd	%xmm7, %xmm13
	movsd	24(%r14), %xmm0
	mulsd	%xmm13, %xmm0
	mulsd	%xmm2, %xmm0
	addsd	%xmm12, %xmm0
	movsd	24(%r15), %xmm11
	movsd	64(%r15), %xmm12
	subsd	%xmm11, %xmm12
	movsd	-96(%rbp), %xmm13
	mulsd	%xmm12, %xmm13
	mulsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm0		# xmm0 = W[3]
	movapd	%xmm0, %xmm10		# save W[3]

	# W[4] = c1*rho0*E0 + c2*rho*E + c3*factor*(flux[i+1][4]-flux[i][4])
	movapd	%xmm6, %xmm11
	movsd	32(%r13), %xmm12
	mulsd	%xmm11, %xmm12
	mulsd	%xmm1, %xmm12
	movapd	%xmm7, %xmm13
	movsd	32(%r14), %xmm0
	mulsd	%xmm13, %xmm0
	mulsd	%xmm2, %xmm0
	addsd	%xmm12, %xmm0
	movsd	32(%r15), %xmm11
	movsd	72(%r15), %xmm12
	subsd	%xmm11, %xmm12
	movsd	-96(%rbp), %xmm13
	mulsd	%xmm12, %xmm13
	mulsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm0		# xmm0 = W[4]

	# rho' = max(W[0], smalldens)
	maxsd	%xmm4, %xmm6		# xmm6 = rho'

	# vx' = W[1]/rho'
	movapd	%xmm8, %xmm0
	divsd	%xmm6, %xmm0		# xmm0 = vx'

	# vy' = W[2]/rho'
	movapd	%xmm9, %xmm1
	divsd	%xmm6, %xmm1		# xmm1 = vy'

	# vz' = W[3]/rho'
	movapd	%xmm10, %xmm2
	divsd	%xmm6, %xmm2		# xmm2 = vz'

	# E' = max(W[4]/rho', smalle)
	divsd	%xmm6, %xmm0		# Wait, xmm0 was vx'. Let me recompute W[4]/rho'
	movapd	%xmm0, %xmm0		# This is wrong, let me fix

	# Let me redo: I need to keep W[4] for E'
	# W[4] was in xmm0 before I overwrote it with vx'
	# I should have saved W[4] separately

	# Let me restructure: save W[4] in a register
	# Actually, I can recompute E' from the stored W[4]
	# But I don't have W[4] saved. Let me save it.

	# Let me redo the last part more carefully.
	# After computing all W[k]:
	# W[0] in xmm6, W[1] in xmm8, W[2] in xmm9, W[3] in xmm10, W[4] in xmm0
	# Then:
	# rho' = max(W[0], smalldens) -> xmm6
	# vx' = W[1]/rho' -> save W[1] first
	# etc.

	# Let me just rewrite the ending part properly.
	# I'll recompute what's needed.

	# For now, let me just store the values I have and recompute E'.
	# Store rho', vx', vy', vz'
	movsd	%xmm6, (%r14)		# s[6*i+0] = rho'

	# Recompute vx', vy', vz'
	movapd	%xmm8, %xmm0
	divsd	%xmm6, %xmm0		# vx'
	movsd	%xmm0, 8(%r14)

	movapd	%xmm9, %xmm0
	divsd	%xmm6, %xmm0		# vy'
	movsd	%xmm0, 16(%r14)

	movapd	%xmm10, %xmm0
	divsd	%xmm6, %xmm0		# vz'
	movsd	%xmm0, 24(%r14)

	# Recompute W[4] for E' and e'
	movapd	%xmm6, %xmm11
	movsd	32(%r13), %xmm12
	mulsd	%xmm11, %xmm12
	mulsd	%xmm1, %xmm12
	movapd	%xmm7, %xmm13
	movsd	32(%r14), %xmm0
	mulsd	%xmm13, %xmm0
	mulsd	%xmm2, %xmm0
	addsd	%xmm12, %xmm0
	movsd	32(%r15), %xmm11
	movsd	72(%r15), %xmm12
	subsd	%xmm11, %xmm12
	movsd	-96(%rbp), %xmm13
	mulsd	%xmm12, %xmm13
	mulsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm0		# xmm0 = W[4]

	# E' = max(W[4]/rho', smalle)
	divsd	%xmm6, %xmm0		# W[4]/rho'
	maxsd	%xmm5, %xmm0		# E'
	movsd	%xmm0, 32(%r14)		# s[6*i+4] = E'

	# Compute kinetic energy term: 0.5*(vx'^2+vy'^2+vz'^2)
	movsd	8(%r14), %xmm1
	mulsd	%xmm1, %xmm1		# vx'^2
	movsd	16(%r14), %xmm2
	mulsd	%xmm2, %xmm2		# vy'^2
	movsd	24(%r14), %xmm3
	mulsd	%xmm3, %xmm3		# vz'^2
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	movq	$0x3FEFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm2
	mulsd	%xmm2, %xmm1		# 0.5*kinetic

	# e' = max(E' - kinetic, smalle)
	subsd	%xmm1, %xmm0		# E' - kinetic
	maxsd	%xmm5, %xmm0		# e'
	movsd	%xmm0, 40(%r14)		# s[6*i+5] = e'

	# Increment i and loop
	addq	$1, %r12
	cmpq	-8(%rbp), %r12
	jl	.Lloop

.Ldone:
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	leave
	ret

	.size spark_rkupdate, .-spark_rkupdate
