	.text
	.globl spark_riemann
	.type spark_riemann, @function

spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$320, %rsp

	movq	%rdi, %r15		# n
	movq	%rsi, %rbx		# qm
	movq	%rdx, %r12		# qp
	movq	%rcx, %r13		# shock
	movq	%r8, %r14		# hybrid
	movq	%r9, %rbx		# flux (overwrites qm? no, flux is in r9 originally)
	
	# Wait, let me re-read the arguments
	# rdi = n
	# rsi = qm
	# rdx = qp
	# rcx = shock
	# r8 = hybrid
	# r9 = flux
	# xmm0 = tiny
	
	# I overwrote rbx (qm) with flux. Let me fix the register allocation.
	# Let me re-allocate:
	# r15 = n (rdi)
	# rbx = qm (rsi)
	# r12 = qp (rdx)
	# r13 = shock (rcx)
	# r14 = hybrid (r8)
	# rdi = flux (r9) -- but rdi is n... let me use a different register
	# Actually, n is in rdi originally. Let me use:
	# r15 = n
	# rbx = qm
	# r12 = qp
	# r13 = shock
	# r14 = hybrid
	# rcx = flux
	# tiny stored on stack

	movq	%rdi, %r15		# n
	movq	%rsi, %rbx		# qm
	movq	%rdx, %r12		# qp
	movq	%rcx, %r13		# shock
	movq	%r8, %r14		# hybrid
	movq	%r9, %rcx		# flux
	movsd	%xmm0, 312(%rsp)	# tiny

	movq	$0, %rax
.Lloop:
	cmpq	%r15, %rax
	jg	.Lend

	# L = qp + 56*f
	movq	%rax, %rdx
	imulq	$56, %rdx
	addq	%r12, %rdx		# rdx = L

	# R = qm + 56*(f+1)
	movq	%rax, %r8
	addq	$1, %r8
	imulq	$56, %r8
	addq	%rbx, %r8		# r8 = R

	# F = flux + 40*f
	movq	%rax, %r9
	imulq	$40, %r9
	addq	%rcx, %r9		# r9 = F

	# Load values
	movsd	(%rdx), %xmm0		# rL
	movsd	8(%rdx), %xmm1		# uL
	movsd	32(%rdx), %xmm2		# pL
	movsd	(%r8), %xmm3		# rR
	movsd	8(%r8), %xmm4		# uR
	movsd	32(%r8), %xmm5		# pR

	# Tiny check
	movsd	312(%rsp), %xmm6		# tiny
	# Check rL < tiny && rL > 0
	ucomisd	%xmm6, %xmm0
	jbe	.Lcheck_rR
	ucomisd	%xmm0, %xmm6
	jbe	.Lcheck_rR
	jmp	.Ltiny

.Lcheck_rR:
	# Check rR < tiny && rR > 0
	ucomisd	%xmm6, %xmm3
	jbe	.Lcheck_pL
	ucomisd	%xmm3, %xmm6
	jbe	.Lcheck_pL
	jmp	.Ltiny

.Lcheck_pL:
	# Check pL < tiny && pL > 0
	ucomisd	%xmm6, %xmm2
	jbe	.Lcheck_pR
	ucomisd	%xmm2, %xmm6
	jbe	.Lcheck_pR
	jmp	.Ltiny

.Lcheck_pR:
	# Check pR < tiny && pR > 0
	ucomisd	%xmm6, %xmm5
	jbe	.Lnot_tiny
	ucomisd	%xmm5, %xmm6
	jbe	.Lnot_tiny
	jmp	.Ltiny

.Ltiny:
	# F[0..4] = 0
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%r9)
	movsd	%xmm0, 8(%r9)
	movsd	%xmm0, 16(%r9)
	movsd	%xmm0, 24(%r9)
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext

.Lnot_tiny:
	# Compute cL and cR
	movsd	40(%rdx), %xmm7		# GAMC_L
	mulsd	%xmm2, %xmm7		# GAMC_L * pL
	divsd	%xmm0, %xmm7		# / rL
	sqrtsd	%xmm7, %xmm7		# cL

	movsd	40(%r8), %xmm8		# GAMC_R
	mulsd	%xmm5, %xmm8		# GAMC_R * pR
	divsd	%xmm3, %xmm8		# / rR
	sqrtsd	%xmm8, %xmm8		# cR

	# Compute SL and SR
	movsd	%xmm1, %xmm9
	subsd	%xmm7, %xmm9		# uL - cL
	movsd	%xmm4, %xmm10
	subsd	%xmm8, %xmm10		# uR - cR
	minsd	%xmm10, %xmm9		# SL = min(uL-cL, uR-cR)

	movsd	%xmm1, %xmm11
	addsd	%xmm7, %xmm11		# uL + cL
	movsd	%xmm4, %xmm12
	addsd	%xmm8, %xmm12		# uR + cR
	maxsd	%xmm12, %xmm11		# SR = max(uL+cL, uR+cR)

	# Store SL, SR
	movsd	%xmm9, 248(%rsp)		# SL
	movsd	%xmm11, 256(%rsp)		# SR

	# u2L = VELX^2 + VELY^2 + VELZ^2
	movsd	8(%rdx), %xmm7		# VELX_L
	mulsd	%xmm7, %xmm7		# VELX^2
	movsd	16(%rdx), %xmm8		# VELY_L
	mulsd	%xmm8, %xmm8		# VELY^2
	addsd	%xmm8, %xmm7		# + VELY^2
	movsd	24(%rdx), %xmm8		# VELZ_L
	mulsd	%xmm8, %xmm8		# VELZ^2
	addsd	%xmm8, %xmm7		# u2L
	movsd	%xmm7, 264(%rsp)		# store u2L

	# UL[0] = rL
	movsd	%xmm0, 0(%rsp)
	# UL[1] = rL * VELX
	movsd	8(%rdx), %xmm7
	mulsd	%xmm0, %xmm7
	movsd	%xmm7, 8(%rsp)
	# UL[2] = rL * VELY
	movsd	16(%rdx), %xmm7
	mulsd	%xmm0, %xmm7
	movsd	%xmm7, 16(%rsp)
	# UL[3] = rL * VELZ
	movsd	24(%rdx), %xmm7
	mulsd	%xmm0, %xmm7
	movsd	%xmm7, 24(%rsp)
	# UL[4] = 0.5 * rL * u2L + RHOE
	movsd	264(%rsp), %xmm7
	mulsd	%xmm0, %xmm7		# rL * u2L
	movsd	$0.5, %xmm8
	mulsd	%xmm8, %xmm7		# 0.5 * rL * u2L
	movsd	48(%rdx), %xmm8		# RHOE_L
	addsd	%xmm8, %xmm7
	movsd	%xmm7, 32(%rsp)

	# u2R
	movsd	8(%r8), %xmm7		# VELX_R
	mulsd	%xmm7, %xmm7
	movsd	16(%r8), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7
	movsd	24(%r8), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7		# u2R
	movsd	%xmm7, 272(%rsp)		# store u2R

	# UR[0] = rR
	movsd	%xmm3, 40(%rsp)
	# UR[1] = rR * VELX
	movsd	8(%r8), %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, 48(%rsp)
	# UR[2] = rR * VELY
	movsd	16(%r8), %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, 56(%rsp)
	# UR[3] = rR * VELZ
	movsd	24(%r8), %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, 64(%rsp)
	# UR[4] = 0.5 * rR * u2R + RHOE
	movsd	272(%rsp), %xmm7
	mulsd	%xmm3, %xmm7
	movsd	$0.5, %xmm8
	mulsd	%xmm8, %xmm7
	movsd	48(%r8), %xmm8
	addsd	%xmm8, %xmm7
	movsd	%xmm7, 72(%rsp)

	# FL[0] = rL * uL
	movsd	%xmm0, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm7, 80(%rsp)
	# FL[1] = FL[0] * uL + pL
	movsd	%xmm7, %xmm8
	mulsd	%xmm1, %xmm8
	addsd	%xmm2, %xmm8
	movsd	%xmm8, 88(%rsp)
	# FL[2] = FL[0] * VELY
	movsd	16(%rdx), %xmm7
	mulsd	%xmm7, %xmm8
	movsd	%xmm8, 96(%rsp)
	# FL[3] = FL[0] * VELZ
	movsd	24(%rdx), %xmm7
	mulsd	%xmm7, %xmm8
	movsd	%xmm8, 104(%rsp)
	# FL[4] = (UL[4] + pL) * uL
	movsd	32(%rsp), %xmm7
	addsd	%xmm2, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm7, 112(%rsp)

	# FR[0] = rR * uR
	movsd	%xmm3, %xmm7
	mulsd	%xmm4, %xmm7
	movsd	%xmm7, 120(%rsp)
	# FR[1] = FR[0] * uR + pR
	movsd	%xmm7, %xmm8
	mulsd	%xmm4, %xmm8
	addsd	%xmm5, %xmm8
	movsd	%xmm8, 128(%rsp)
	# FR[2] = FR[0] * VELY
	movsd	16(%r8), %xmm7
	mulsd	%xmm7, %xmm8
	movsd	%xmm8, 136(%rsp)
	# FR[3] = FR[0] * VELZ
	movsd	24(%r8), %xmm7
	mulsd	%xmm7, %xmm8
	movsd	%xmm8, 144(%rsp)
	# FR[4] = (UR[4] + pR) * uR
	movsd	72(%rsp), %xmm7
	addsd	%xmm5, %xmm7
	mulsd	%xmm4, %xmm7
	movsd	%xmm7, 152(%rsp)

	# Check hybrid
	testq	%r14, %r14
	jz	.Lnon_hybrid

	# Check shock[f] || shock[f+1]
	leaq	(%r13, %rax, 8), %rdx
	movq	(%rdx), %rdx
	movq	8(%rdx), %r8
	orq	%rdx, %r8
	jz	.Lnon_hybrid

	# Hybrid branch
	# if SL > 0: F = FL
	movsd	248(%rsp), %xmm9		# SL
	xorpd	%xmm7, %xmm7
	ucomisd	%xmm7, %xmm9
	jbe	.Lhybrid_check_SR
	# SL > 0: F = FL
	movsd	80(%rsp), %xmm7
	movsd	%xmm7, (%r9)
	movsd	88(%rsp), %xmm7
	movsd	%xmm7, 8(%r9)
	movsd	96(%rsp), %xmm7
	movsd	%xmm7, 16(%r9)
	movsd	104(%rsp), %xmm7
	movsd	%xmm7, 24(%r9)
	movsd	112(%rsp), %xmm7
	movsd	%xmm7, 32(%r9)
	jmp	.Lnext

.Lhybrid_check_SR:
	# if SR < 0: F = FR
	movsd	256(%rsp), %xmm9		# SR
	ucomisd	%xmm9, %xmm7
	jbe	.Lhybrid_mix
	# SR < 0: F = FR
	movsd	120(%rsp), %xmm7
	movsd	%xmm7, (%r9)
	movsd	128(%rsp), %xmm7
	movsd	%xmm7, 8(%r9)
	movsd	136(%rsp), %xmm7
	movsd	%xmm7, 16(%r9)
	movsd	144(%rsp), %xmm7
	movsd	%xmm7, 24(%r9)
	movsd	152(%rsp), %xmm7
	movsd	%xmm7, 32(%r9)
	jmp	.Lnext

.Lhybrid_mix:
	# F[v] = (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL)
	movsd	248(%rsp), %xmm7		# SL
	movsd	256(%rsp), %xmm8		# SR
	subsd	%xmm7, %xmm8		# SR - SL
	movsd	%xmm8, 160(%rsp)		# store SR-SL
	mulsd	%xmm7, %xmm8		# SR * SL
	movsd	%xmm8, 168(%rsp)		# store SR*SL

	# v=0
	movsd	80(%rsp), %xmm9
	mulsd	256(%rsp), %xmm9		# SR * FL[0]
	movsd	120(%rsp), %xmm10
	mulsd	248(%rsp), %xmm10		# SL * FR[0]
	subsd	%xmm10, %xmm9
	movsd	40(%rsp), %xmm10
	subsd	0(%rsp), %xmm10		# UR[0] - UL[0]
	mulsd	168(%rsp), %xmm10
	addsd	%xmm10, %xmm9
	divsd	160(%rsp), %xmm9
	movsd	%xmm9, (%r9)
	# v=1
	movsd	88(%rsp), %xmm9
	mulsd	256(%rsp), %xmm9
	movsd	128(%rsp), %xmm10
	mulsd	248(%rsp), %xmm10
	subsd	%xmm10, %xmm9
	movsd	48(%rsp), %xmm10
	subsd	8(%rsp), %xmm10
	mulsd	168(%rsp), %xmm10
	addsd	%xmm10, %xmm9
	divsd	160(%rsp), %xmm9
	movsd	%xmm9, 8(%r9)
	# v=2
	movsd	96(%rsp), %xmm9
	mulsd	256(%rsp), %xmm9
	movsd	136(%rsp), %xmm10
	mulsd	248(%rsp), %xmm10
	subsd	%xmm10, %xmm9
	movsd	56(%rsp), %xmm10
	subsd	16(%rsp), %xmm10
	mulsd	168(%rsp), %xmm10
	addsd	%xmm10, %xmm9
	divsd	160(%rsp), %xmm9
	movsd	%xmm9, 16(%r9)
	# v=3
	movsd	104(%rsp), %xmm9
	mulsd	256(%rsp), %xmm9
	movsd	144(%rsp), %xmm10
	mulsd	248(%rsp), %xmm10
	subsd	%xmm10, %xmm9
	movsd	64(%rsp), %xmm10
	subsd	24(%rsp), %xmm10
	mulsd	168(%rsp), %xmm10
	addsd	%xmm10, %xmm9
	divsd	160(%rsp), %xmm9
	movsd	%xmm9, 24(%r9)
	# v=4
	movsd	112(%rsp), %xmm9
	mulsd	256(%rsp), %xmm9
	movsd	152(%rsp), %xmm10
	mulsd	248(%rsp), %xmm10
	subsd	%xmm10, %xmm9
	movsd	72(%rsp), %xmm10
	subsd	32(%rsp), %xmm10
	mulsd	168(%rsp), %xmm10
	addsd	%xmm10, %xmm9
	divsd	160(%rsp), %xmm9
	movsd	%xmm9, 32(%r9)
	jmp	.Lnext

.Lnon_hybrid:
	# if SL >= 0: F = FL
	movsd	248(%rsp), %xmm9
	xorpd	%xmm7, %xmm7
	ucomisd	%xmm7, %xmm9
	jb	.Lcompute_qs
	# SL >= 0: F = FL
	movsd	80(%rsp), %xmm7
	movsd	%xmm7, (%r9)
	movsd	88(%rsp), %xmm7
	movsd	%xmm7, 8(%r9)
	movsd	96(%rsp), %xmm7
	movsd	%xmm7, 16(%r9)
	movsd	104(%rsp), %xmm7
	movsd	%xmm7, 24(%r9)
	movsd	112(%rsp), %xmm7
	movsd	%xmm7, 32(%r9)
	jmp	.Lnext

.Lcompute_qs:
	# qs = (rR * uR * (SR - uR) - rL * uL * (SL - uL) + pL - pR) / (rR * (SR - uR) - rL * (SL - uL))
	movsd	256(%rsp), %xmm7		# SR
	movsd	%xmm4, %xmm8
	subsd	%xmm8, %xmm7		# SR - uR
	movsd	248(%rsp), %xmm8		# SL
	movsd	%xmm1, %xmm9
	subsd	%xmm9, %xmm8		# SL - uL
	# numerator = rR * uR * (SR - uR) - rL * uL * (SL - uL) + pL - pR
	movsd	%xmm3, %xmm9
	mulsd	%xmm4, %xmm9		# rR * uR
	mulsd	%xmm7, %xmm9		# * (SR - uR)
	movsd	%xmm0, %xmm10
	mulsd	%xmm1, %xmm10		# rL * uL
	mulsd	%xmm8, %xmm10		# * (SL - uL)
	subsd	%xmm10, %xmm9		# diff
	addsd	%xmm2, %xmm9		# + pL
	subsd	%xmm5, %xmm9		# - pR
	# denominator = rR * (SR - uR) - rL * (SL - uL)
	movsd	%xmm3, %xmm10
	mulsd	%xmm7, %xmm10		# rR * (SR - uR)
	movsd	%xmm0, %xmm7
	mulsd	%xmm8, %xmm7		# rL * (SL - uL)
	subsd	%xmm7, %xmm10
	divsd	%xmm10, %xmm9		# qs
	movsd	%xmm9, 176(%rsp)		# qs

	# nL = SL - uL, dL = SL - qs, nR = SR - uR, dR = SR - qs
	movsd	248(%rsp), %xmm7
	subsd	%xmm1, %xmm7		# nL = SL - uL
	movsd	%xmm7, 184(%rsp)		# nL
	movsd	248(%rsp), %xmm7
	subsd	176(%rsp), %xmm7		# dL = SL - qs
	movsd	%xmm7, 192(%rsp)		# dL
	movsd	256(%rsp), %xmm7
	subsd	%xmm4, %xmm7		# nR = SR - uR
	movsd	%xmm7, 200(%rsp)		# nR
	movsd	256(%rsp), %xmm7
	subsd	176(%rsp), %xmm7		# dR = SR - qs
	movsd	%xmm7, 208(%rsp)		# dR

	# ps = rL * nL * (qs - uL) + pL
	movsd	176(%rsp), %xmm7
	subsd	%xmm1, %xmm7		# qs - uL
	movsd	%xmm0, %xmm8
	mulsd	184(%rsp), %xmm8		# rL * nL
	mulsd	%xmm7, %xmm8		# * (qs - uL)
	addsd	%xmm2, %xmm8		# + pL
	movsd	%xmm8, 216(%rsp)		# ps

	# if qs >= 0: S = SL, U = UL, FF = FL
	movsd	176(%rsp), %xmm9
	xorpd	%xmm7, %xmm7
	ucomisd	%xmm7, %xmm9
	jb	.Lcheck_SR
	# qs >= 0
	movsd	248(%rsp), %xmm7		# S = SL
	# US[0] = UL[0] * nL / dL
	movsd	0(%rsp), %xmm8
	mulsd	184(%rsp), %xmm8
	divsd	192(%rsp), %xmm8
	movsd	%xmm8, 224(%rsp)
	# US[1] = US[0] * qs
	movsd	224(%rsp), %xmm8
	mulsd	176(%rsp), %xmm8
	movsd	%xmm8, 232(%rsp)
	# US[2] = UL[2] * nL / dL
	movsd	16(%rsp), %xmm8
	mulsd	184(%rsp), %xmm8
	divsd	192(%rsp), %xmm8
	movsd	%xmm8, 240(%rsp)
	# US[3] = UL[3] * nL / dL
	movsd	24(%rsp), %xmm8
	mulsd	184(%rsp), %xmm8
	divsd	192(%rsp), %xmm8
	movsd	%xmm8, 240(%rsp)
	# US[4] = UL[4] * nL / dL + (ps * qs - pL * uL) / dL
	movsd	32(%rsp), %xmm8
	mulsd	184(%rsp), %xmm8
	divsd	192(%rsp), %xmm8
	movsd	216(%rsp), %xmm7
	mulsd	176(%rsp), %xmm7		# ps * qs
	movsd	%xmm2, %xmm9
	mulsd	%xmm1, %xmm9		# pL * uL
	subsd	%xmm9, %xmm7		# ps*qs - pL*uL
	divsd	192(%rsp), %xmm7
	addsd	%xmm7, %xmm8
	movsd	%xmm8, 248(%rsp)		# US[4]
	# Now compute F[v] = FL[v] + S * (US[v] - UL[v])
	# F[0] = FL[0] + SL * (US[0] - UL[0])
	movsd	224(%rsp), %xmm8
	subsd	0(%rsp), %xmm8		# US[0] - UL[0]
	mulsd	248(%rsp), %xmm8		# * S (SL)
	addsd	80(%rsp), %xmm8		# + FL[0]
	movsd	%xmm8, (%r9)
	# F[1]
	movsd	232(%rsp), %xmm8
	subsd	8(%rsp), %xmm8
	mulsd	248(%rsp), %xmm8
	addsd	88(%rsp), %xmm8
	movsd	%xmm8, 8(%r9)
	# F[2]
	movsd	240(%rsp), %xmm8
	subsd	16(%rsp), %xmm8
	mulsd	248(%rsp), %xmm8
	addsd	96(%rsp), %xmm8
	movsd	%xmm8, 16(%r9)
	# F[3]
	movsd	240(%rsp), %xmm8
	subsd	24(%rsp), %xmm8
	mulsd	248(%rsp), %xmm8
	addsd	104(%rsp), %xmm8
	movsd	%xmm8, 24(%r9)
	# F[4]
	movsd	248(%rsp), %xmm8
	subsd	32(%rsp), %xmm8
	mulsd	248(%rsp), %xmm8
	addsd	112(%rsp), %xmm8
	movsd	%xmm8, 32(%r9)
	jmp	.Lnext

.Lcheck_SR:
	# if SR >= 0: S = SR, U = UR, FF = FR
	movsd	256(%rsp), %xmm9
	ucomisd	%xmm7, %xmm9
	jb	.Luse_FR
	# SR >= 0
	movsd	256(%rsp), %xmm7		# S = SR
	# US[0] = UR[0] * nR / dR
	movsd	40(%rsp), %xmm8
	mulsd	200(%rsp), %xmm8
	divsd	208(%rsp), %xmm8
	movsd	%xmm8, 224(%rsp)
	# US[1] = US[0] * qs
	movsd	224(%rsp), %xmm8
	mulsd	176(%rsp), %xmm8
	movsd	%xmm8, 232(%rsp)
	# US[2] = UR[2] * nR / dR
	movsd	56(%rsp), %xmm8
	mulsd	200(%rsp), %xmm8
	divsd	208(%rsp), %xmm8
	movsd	%xmm8, 240(%rsp)
	# US[3] = UR[3] * nR / dR
	movsd	64(%rsp), %xmm8
	mulsd	200(%rsp), %xmm8
	divsd	208(%rsp), %xmm8
	movsd	%xmm8, 240(%rsp)
	# US[4] = UR[4] * nR / dR + (ps * qs - pR * uR) / dR
	movsd	72(%rsp), %xmm8
	mulsd	200(%rsp), %xmm8
	divsd	208(%rsp), %xmm8
	movsd	216(%rsp), %xmm7
	mulsd	176(%rsp), %xmm7		# ps * qs
	movsd	%xmm5, %xmm9
	mulsd	%xmm4, %xmm9		# pR * uR
	subsd	%xmm9, %xmm7
	divsd	208(%rsp), %xmm7
	addsd	%xmm7, %xmm8
	movsd	%xmm8, 248(%rsp)		# US[4]
	# Now compute F[v] = FR[v] + S * (US[v] - UR[v])
	# F[0] = FR[0] + SR * (US[0] - UR[0])
	movsd	224(%rsp), %xmm8
	subsd	40(%rsp), %xmm8		# US[0] - UR[0]
	mulsd	256(%rsp), %xmm8		# * S (SR)
	addsd	120(%rsp), %xmm8		# + FR[0]
	movsd	%xmm8, (%r9)
	# F[1]
	movsd	232(%rsp), %xmm8
	subsd	48(%rsp), %xmm8
	mulsd	256(%rsp), %xmm8
	addsd	128(%rsp), %xmm8
	movsd	%xmm8, 8(%r9)
	# F[2]
	movsd	240(%rsp), %xmm8
	subsd	56(%rsp), %xmm8
	mulsd	256(%rsp), %xmm8
	addsd	136(%rsp), %xmm8
	movsd	%xmm8, 16(%r9)
	# F[3]
	movsd	240(%rsp), %xmm8
	subsd	64(%rsp), %xmm8
	mulsd	256(%rsp), %xmm8
	addsd	144(%rsp), %xmm8
	movsd	%xmm8, 24(%r9)
	# F[4]
	movsd	248(%rsp), %xmm8
	subsd	72(%rsp), %xmm8
	mulsd	256(%rsp), %xmm8
	addsd	152(%rsp), %xmm8
	movsd	%xmm8, 32(%r9)
	jmp	.Lnext

.Luse_FR:
	# F = FR
	movsd	120(%rsp), %xmm7
	movsd	%xmm7, (%r9)
	movsd	128(%rsp), %xmm7
	movsd	%xmm7, 8(%r9)
	movsd	136(%rsp), %xmm7
	movsd	%xmm7, 16(%r9)
	movsd	144(%rsp), %xmm7
	movsd	%xmm7, 24(%r9)
	movsd	152(%rsp), %xmm7
	movsd	%xmm7, 32(%r9)
	jmp	.Lnext

.Lnext:
	incq	%rax
	jmp	.Lloop

.Lend:
	addq	$320, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_riemann, .-spark_riemann
	.section .note.GNU-stack,"",@progbits
