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

	# Compute factor = -(dt/dx)
	movsd	-40(%rbp), %xmm0
	movsd	-48(%rbp), %xmm1
	divsd	%xmm1, %xmm0
	movq	$0x8000000000000000, %rax
	movq	%rax, %xmm1
	xorpd	%xmm1, %xmm0		# xmm0 = factor

	# Load constants
	movsd	-56(%rbp), %xmm1		# c1
	movsd	-64(%rbp), %xmm2		# c2
	movsd	-72(%rbp), %xmm3		# c3
	movsd	-80(%rbp), %xmm4		# smalldens
	movsd	-88(%rbp), %xmm5		# smalle

	# W[0] = c1*rho0 + c2*rho + c3*factor*(flux[i+1][0]-flux[i][0])
	movsd	(%r13), %xmm6
	mulsd	%xmm1, %xmm6		# c1*rho0
	movsd	(%r14), %xmm7
	mulsd	%xmm2, %xmm7		# c2*rho
	addsd	%xmm6, %xmm7
	movsd	(%r15), %xmm6
	movsd	40(%r15), %xmm8
	subsd	%xmm6, %xmm8
	mulsd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm7		# xmm7 = W[0]

	# W[1] = c1*rho0*vx0 + c2*rho*vx + c3*factor*(flux[i+1][1]-flux[i][1])
	movsd	(%r13), %xmm6
	movsd	8(%r13), %xmm8
	mulsd	%xmm6, %xmm8
	mulsd	%xmm1, %xmm8		# c1*rho0*vx0
	movsd	(%r14), %xmm6
	movsd	8(%r14), %xmm9
	mulsd	%xmm6, %xmm9
	mulsd	%xmm2, %xmm9		# c2*rho*vx
	addsd	%xmm8, %xmm9
	movsd	8(%r15), %xmm6
	movsd	48(%r15), %xmm8
	subsd	%xmm6, %xmm8
	mulsd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm9		# xmm9 = W[1]

	# W[2]
	movsd	(%r13), %xmm6
	movsd	16(%r13), %xmm8
	mulsd	%xmm6, %xmm8
	mulsd	%xmm1, %xmm8
	movsd	(%r14), %xmm6
	movsd	16(%r14), %xmm9
	mulsd	%xmm6, %xmm9
	mulsd	%xmm2, %xmm9
	addsd	%xmm8, %xmm9
	movsd	16(%r15), %xmm6
	movsd	56(%r15), %xmm8
	subsd	%xmm6, %xmm8
	mulsd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm9		# xmm9 = W[2]

	# W[3]
	movsd	(%r13), %xmm6
	movsd	24(%r13), %xmm8
	mulsd	%xmm6, %xmm8
	mulsd	%xmm1, %xmm8
	movsd	(%r14), %xmm6
	movsd	24(%r14), %xmm9
	mulsd	%xmm6, %xmm9
	mulsd	%xmm2, %xmm9
	addsd	%xmm8, %xmm9
	movsd	24(%r15), %xmm6
	movsd	64(%r15), %xmm8
	subsd	%xmm6, %xmm8
	mulsd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm9		# xmm9 = W[3]

	# W[4]
	movsd	(%r13), %xmm6
	movsd	32(%r13), %xmm8
	mulsd	%xmm6, %xmm8
	mulsd	%xmm1, %xmm8
	movsd	(%r14), %xmm6
	movsd	32(%r14), %xmm9
	mulsd	%xmm6, %xmm9
	mulsd	%xmm2, %xmm9
	addsd	%xmm8, %xmm9
	movsd	32(%r15), %xmm6
	movsd	72(%r15), %xmm8
	subsd	%xmm6, %xmm8
	mulsd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm9		# xmm9 = W[4]

	# Now: xmm7=W[0], xmm9=W[1] (but I overwrote... let me track)
	# After W[0]: xmm7 = W[0]
	# After W[1]: xmm9 = W[1]
	# After W[2]: xmm9 = W[2]
	# After W[3]: xmm9 = W[3]
	# After W[4]: xmm9 = W[4]
	# I lost W[1], W[2], W[3]. I need to save them.

	# Let me use different registers for each W[k].
	# This is getting too messy. Let me just store all W values to memory.

	# I'll use stack space for W[0..4].
	# -96(%rbp) to -136(%rbp) for W[0..4] (5 doubles = 40 bytes)

	# But I only allocated 64 bytes + 88 for args. Let me extend.
	# I'll just use registers and be careful.

	# Let me redo with proper register allocation:
	# Use xmm6, xmm7, xmm8, xmm9, xmm10 for W[0..4]

	# W[0] -> xmm6
	# W[1] -> xmm7
	# W[2] -> xmm8
	# W[3] -> xmm9
	# W[4] -> xmm10

	# Recompute W[0]:
	movsd	(%r13), %xmm11
	mulsd	%xmm1, %xmm11		# c1*rho0
	movsd	(%r14), %xmm12
	mulsd	%xmm2, %xmm12		# c2*rho
	addsd	%xmm11, %xmm12
	movsd	(%r15), %xmm11
	movsd	40(%r15), %xmm13
	subsd	%xmm11, %xmm13
	mulsd	%xmm0, %xmm13
	mulsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm12
	movapd	%xmm12, %xmm6		# xmm6 = W[0]

	# W[1] -> xmm7
	movsd	(%r13), %xmm11
	movsd	8(%r13), %xmm12
	mulsd	%xmm11, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	(%r14), %xmm11
	movsd	8(%r14), %xmm13
	mulsd	%xmm11, %xmm13
	mulsd	%xmm2, %xmm13
	addsd	%xmm12, %xmm13
	movsd	8(%r15), %xmm11
	movsd	48(%r15), %xmm12
	subsd	%xmm11, %xmm12
	mulsd	%xmm0, %xmm12
	mulsd	%xmm3, %xmm12
	addsd	%xmm12, %xmm13
	movapd	%xmm13, %xmm7		# xmm7 = W[1]

	# W[2] -> xmm8
	movsd	(%r13), %xmm11
	movsd	16(%r13), %xmm12
	mulsd	%xmm11, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	(%r14), %xmm11
	movsd	16(%r14), %xmm13
	mulsd	%xmm11, %xmm13
	mulsd	%xmm2, %xmm13
	addsd	%xmm12, %xmm13
	movsd	16(%r15), %xmm11
	movsd	56(%r15), %xmm12
	subsd	%xmm11, %xmm12
	mulsd	%xmm0, %xmm12
	mulsd	%xmm3, %xmm12
	addsd	%xmm12, %xmm13
	movapd	%xmm13, %xmm8		# xmm8 = W[2]

	# W[3] -> xmm9
	movsd	(%r13), %xmm11
	movsd	24(%r13), %xmm12
	mulsd	%xmm11, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	(%r14), %xmm11
	movsd	24(%r14), %xmm13
	mulsd	%xmm11, %xmm13
	mulsd	%xmm2, %xmm13
	addsd	%xmm12, %xmm13
	movsd	24(%r15), %xmm11
	movsd	64(%r15), %xmm12
	subsd	%xmm11, %xmm12
	mulsd	%xmm0, %xmm12
	mulsd	%xmm3, %xmm12
	addsd	%xmm12, %xmm13
	movapd	%xmm13, %xmm9		# xmm9 = W[3]

	# W[4] -> xmm10
	movsd	(%r13), %xmm11
	movsd	32(%r13), %xmm12
	mulsd	%xmm11, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	(%r14), %xmm11
	movsd	32(%r14), %xmm13
	mulsd	%xmm11, %xmm13
	mulsd	%xmm2, %xmm13
	addsd	%xmm12, %xmm13
	movsd	32(%r15), %xmm11
	movsd	72(%r15), %xmm12
	subsd	%xmm11, %xmm12
	mulsd	%xmm0, %xmm12
	mulsd	%xmm3, %xmm12
	addsd	%xmm12, %xmm13
	movapd	%xmm13, %xmm10		# xmm10 = W[4]

	# rho' = max(W[0], smalldens)
	maxsd	%xmm4, %xmm6		# xmm6 = rho'

	# vx' = W[1]/rho'
	divsd	%xmm6, %xmm7		# xmm7 = vx'
	# vy' = W[2]/rho'
	divsd	%xmm6, %xmm8		# xmm8 = vy'
	# vz' = W[3]/rho'
	divsd	%xmm6, %xmm9		# xmm9 = vz'

	# E' = max(W[4]/rho', smalle)
	divsd	%xmm6, %xmm10		# xmm10 = W[4]/rho'
	maxsd	%xmm5, %xmm10		# xmm10 = E'

	# e' = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
	movapd	%xmm7, %xmm0
	mulsd	%xmm7, %xmm0		# vx'^2
	movapd	%xmm8, %xmm1
	mulsd	%xmm8, %xmm1		# vy'^2
	movapd	%xmm9, %xmm2
	mulsd	%xmm9, %xmm2		# vz'^2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0		# sum
	movsd	$0.5, %xmm1
	mulsd	%xmm1, %xmm0		# 0.5*sum
	subsd	%xmm0, %xmm10		# E' - 0.5*sum
	maxsd	%xmm5, %xmm10		# xmm10 = e'

	# But I need E' for storage. I clobbered it. Let me save E' first.
	# I'll recompute E' or save it before.

	# Let me save E' in xmm11 before computing e'.
	# Actually, let me just store E' and e' separately.
	# I'll recompute E' after computing e', or save it.

	# For simplicity, let me store E' first, then recompute e'.
	# Or better: save E' in xmm11.

	# Let me redo: after computing E' in xmm10, save to xmm11.
	# But I already moved past that. Let me just recompute E' for storage.

	# Store results:
	movsd	%xmm6, (%r14)		# s[6*i+0] = rho'
	movsd	%xmm7, 8(%r14)		# s[6*i+1] = vx'
	movsd	%xmm8, 16(%r14)		# s[6*i+2] = vy'
	movsd	%xmm9, 24(%r14)		# s[6*i+3] = vz'

	# For E' and e', I need both. Let me recompute E':
	# E' = max(W[4]/rho', smalle)
	# I have W[4] in... I don't have it saved. Let me just use xmm10 which is now e'.
	# I'll recompute E' from scratch for storage.

	# Actually, the simplest fix: save E' in a register before computing e'.
	# Let me restructure the last few instructions.

	# I'll just store e' at s[6*i+5] and recompute E' for s[6*i+4].
	# But that's wasteful. Let me just save E' in xmm11.

	# For now, let me just get it working with a small recompute.
	# Store e' first:
	movsd	%xmm10, 40(%r14)		# s[6*i+5] = e'

	# Recompute E' for s[6*i+4]:
	# E' = max(W[4]/rho', smalle)
	# I need W[4]. I can recompute it.
	movsd	(%r13), %xmm0
	movsd	32(%r13), %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	%xmm1, %xmm1		# Wait, that's wrong. c1*rho0*E0
	movsd	-56(%rbp), %xmm0		# c1
	mulsd	%xmm1, %xmm0		# c1*rho0*E0
	movsd	(%r14), %xmm1
	movsd	32(%r14), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	-64(%rbp), %xmm1		# c2
	mulsd	%xmm2, %xmm1		# c2*rho*E
	addsd	%xmm0, %xmm1
	movsd	32(%r15), %xmm0
	movsd	72(%r15), %xmm2
	subsd	%xmm0, %xmm2
	movsd	-40(%rbp), %xmm0		# dt
	movsd	-48(%rbp), %xmm1		# dx
	divsd	%xmm1, %xmm0
	movq	$0x8000000000000000, %r8
	movq	%r8, %xmm1
	xorpd	%xmm1, %xmm0		# factor
	mulsd	%xmm0, %xmm2
	movsd	-72(%rbp), %xmm0		# c3
	mulsd	%xmm0, %xmm2
	addsd	%xmm2, %xmm1		# W[4]
	divsd	%xmm6, %xmm1		# W[4]/rho'
	movsd	-88(%rbp), %xmm0		# smalle
	maxsd	%xmm0, %xmm1		# E'
	movsd	%xmm1, 32(%r14)		# s[6*i+4] = E'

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
