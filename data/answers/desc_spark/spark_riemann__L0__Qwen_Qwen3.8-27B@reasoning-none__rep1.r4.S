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
	pushq	%r14
	pushq	%r15
	subq	$264, %rsp

	# Save arguments
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# qm
	movq	%rdx, %r14		# qp
	movq	%rcx, %r15		# shock
	movq	%r8, %r11		# hybrid
	movq	%r9, %rbx		# flux
	movsd	%xmm0, 256(%rsp)	# tiny

	movq	$0, %rax
.Lloop:
	cmpq	%r12, %rax
	jg	.Lend

	# L = qp + 56*f
	leaq	(, %rax, 56), %rdi
	addq	%r14, %rdi		# rdi = L

	# R = qm + 56*(f+1)
	movq	%rax, %rdx
	addq	$1, %rdx
	leaq	(, %rdx, 56), %rdx
	addq	%r13, %rdx		# rdx = R

	# F = flux + 40*f
	movq	%rax, %rcx
	leaq	(, %rcx, 40), %rcx
	addq	%rbx, %rcx		# rcx = F

	# Load values
	movsd	(%rdi), %xmm0		# rL
	movsd	8(%rdi), %xmm1		# uL
	movsd	32(%rdi), %xmm2	# pL
	movsd	(%rdx), %xmm3		# rR
	movsd	8(%rdx), %xmm4		# uR
	movsd	32(%rdx), %xmm5	# pR

	# Tiny check
	movsd	256(%rsp), %xmm6		# tiny

	# Check rL < tiny && rL > 0
	ucomisd	%xmm0, %xmm6
	jbe	.Lcheck_rR
	ucomisd	%xmm6, %xmm0
	jbe	.Lcheck_rR
	jmp	.Ltiny

.Lcheck_rR:
	ucomisd	%xmm3, %xmm6
	jbe	.Lcheck_pL
	ucomisd	%xmm6, %xmm3
	jbe	.Lcheck_pL
	jmp	.Ltiny

.Lcheck_pL:
	ucomisd	%xmm2, %xmm6
	jbe	.Lcheck_pR
	ucomisd	%xmm6, %xmm2
	jbe	.Lcheck_pR
	jmp	.Ltiny

.Lcheck_pR:
	ucomisd	%xmm5, %xmm6
	jbe	.Lnot_tiny
	ucomisd	%xmm6, %xmm5
	jbe	.Lnot_tiny
	jmp	.Ltiny

.Ltiny:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%rcx)
	movsd	%xmm0, 8(%rcx)
	movsd	%xmm0, 16(%rcx)
	movsd	%xmm0, 24(%rcx)
	movsd	%xmm0, 32(%rcx)
	jmp	.Lnext

.Lnot_tiny:
	# Compute cL and cR
	movsd	40(%rdi), %xmm7
	mulsd	%xmm2, %xmm7
	divsd	%xmm0, %xmm7
	sqrtsd	%xmm7, %xmm7

	movsd	40(%rdx), %xmm8
	mulsd	%xmm5, %xmm8
	divsd	%xmm3, %xmm8
	sqrtsd	%xmm8, %xmm8

	# Compute SL and SR
	movsd	%xmm1, %xmm9
	subsd	%xmm7, %xmm9
	movsd	%xmm4, %xmm10
	subsd	%xmm8, %xmm10
	minsd	%xmm10, %xmm9		# SL

	movsd	%xmm1, %xmm11
	addsd	%xmm7, %xmm11
	movsd	%xmm4, %xmm12
	addsd	%xmm8, %xmm12
	maxsd	%xmm12, %xmm11		# SR

	# Store SL, SR
	movsd	%xmm9, 240(%rsp)		# SL
	movsd	%xmm11, 248(%rsp)	# SR

	# u2L = VELX^2 + VELY^2 + VELZ^2
	movsd	8(%rdi), %xmm7
	mulsd	%xmm7, %xmm7
	movsd	16(%rdi), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7
	movsd	24(%rdi), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7
	movsd	%xmm7, 256(%rsp)

	# UL[0..4]
	movsd	%xmm0, 0(%rsp)
	movsd	8(%rdi), %xmm7
	mulsd	%xmm0, %xmm7
	movsd	%xmm7, 8(%rsp)
	movsd	16(%rdi), %xmm7
	mulsd	%xmm0, %xmm7
	movsd	%xmm7, 16(%rsp)
	movsd	24(%rdi), %xmm7
	mulsd	%xmm0, %xmm7
	movsd	%xmm7, 24(%rsp)
	movsd	256(%rsp), %xmm7
	mulsd	%xmm0, %xmm7
	movsd	$0.5, %xmm8
	mulsd	%xmm8, %xmm7
	movsd	48(%rdi), %xmm8
	addsd	%xmm8, %xmm7
	movsd	%xmm7, 32(%rsp)

	# u2R
	movsd	8(%rdx), %xmm7
	mulsd	%xmm7, %xmm7
	movsd	16(%rdx), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7
	movsd	24(%rdx), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7
	movsd	%xmm7, 264(%rsp)

	# UR[0..4]
	movsd	%xmm3, 40(%rsp)
	movsd	8(%rdx), %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, 48(%rsp)
	movsd	16(%rdx), %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, 56(%rsp)
	movsd	24(%rdx), %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, 64(%rsp)
	movsd	264(%rsp), %xmm7
	mulsd	%xmm3, %xmm7
	movsd	$0.5, %xmm8
	mulsd	%xmm8, %xmm7
	movsd	48(%rdx), %xmm8
	addsd	%xmm8, %xmm7
	movsd	%xmm7, 72(%rsp)

	# FL[0..4]
	movsd	%xmm0, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm7, 80(%rsp)
	movsd	%xmm7, %xmm8
	mulsd	%xmm1, %xmm8
	addsd	%xmm2, %xmm8
	movsd	%xmm8, 88(%rsp)
	movsd	16(%rdi), %xmm7
	mulsd	%xmm8, %xmm7
	movsd	%xmm7, 96(%rsp)
	movsd	24(%rdi), %xmm7
	mulsd	%xmm8, %xmm7
	movsd	%xmm7, 104(%rsp)
	movsd	32(%rsp), %xmm7
	addsd	%xmm2, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm7, 112(%rsp)

	# FR[0..4]
	movsd	%xmm3, %xmm7
	mulsd	%xmm4, %xmm7
	movsd	%xmm7, 120(%rsp)
	movsd	%xmm7, %xmm8
	mulsd	%xmm4, %xmm8
	addsd	%xmm5, %xmm8
	movsd	%xmm8, 128(%rsp)
	movsd	16(%rdx), %xmm7
	mulsd	%xmm8, %xmm7
	movsd	%xmm7, 136(%rsp)
	movsd	24(%rdx), %xmm7
	mulsd	%xmm8, %xmm7
	movsd	%xmm7, 144(%rsp)
	movsd	72(%rsp), %xmm7
	addsd	%xmm5, %xmm7
	mulsd	%xmm4, %xmm7
	movsd	%xmm7, 152(%rsp)

	# Check hybrid
	testq	%r11, %r11
	jz	.Lnon_hybrid

	# Check shock[f] || shock[f+1]
	movq	(%r15, %rax, 8), %rdi
	orq	8(%r15, %rax, 8), %rdi
	jz	.Lnon_hybrid

	# Hybrid branch
	movsd	240(%rsp), %xmm9
	xorpd	%xmm7, %xmm7
	ucomisd	%xmm7, %xmm9
	jbe	.Lhybrid_check_SR
	# SL > 0: F = FL
	movsd	80(%rsp), %xmm7
	movsd	%xmm7, (%rcx)
	movsd	88(%rsp), %xmm7
	movsd	%xmm7, 8(%rcx)
	movsd	96(%rsp), %xmm7
	movsd	%xmm7, 16(%rcx)
	movsd	104(%rsp), %xmm7
	movsd	%xmm7, 24(%rcx)
	movsd	112(%rsp), %xmm7
	movsd	%xmm7, 32(%rcx)
	jmp	.Lnext

.Lhybrid_check_SR:
	movsd	248(%rsp), %xmm9
	ucomisd	%xmm9, %xmm7
	jbe	.Lhybrid_mix
	# SR < 0: F = FR
	movsd	120(%rsp), %xmm7
	movsd	%xmm7, (%rcx)
	movsd	128(%rsp), %xmm7
	movsd	%xmm7, 8(%rcx)
	movsd	136(%rsp), %xmm7
	movsd	%xmm7, 16(%rcx)
	movsd	144(%rsp), %xmm7
	movsd	%xmm7, 24(%rcx)
	movsd	152(%rsp), %xmm7
	movsd	%xmm7, 32(%rcx)
	jmp	.Lnext

.Lhybrid_mix:
	# F[v] = (SR * FL[v] - SL * FR[v] + SR * SL * (UR[v] - UL[v])) / (SR - SL)
	movsd	240(%rsp), %xmm7
	movsd	248(%rsp), %xmm8
	subsd	%xmm7, %xmm8		# SR - SL
	movsd	%xmm8, 160(%rsp)
	mulsd	%xmm7, %xmm8
	movsd	%xmm8, 168(%rsp)	# SR * SL

	# v=0
	movsd	80(%rsp), %xmm9
	mulsd	248(%rsp), %xmm9
	movsd	120(%rsp), %xmm10
	mulsd	240(%rsp), %xmm10
	subsd	%xmm10, %xmm9
	movsd	40(%rsp), %xmm10
	subsd	0(%rsp), %xmm10
	mulsd	168(%rsp), %xmm10
	addsd	%xmm10, %xmm9
	divsd	160(%rsp), %xmm9
	movsd	%xmm9, (%rcx)
	# v=1
	movsd	88(%rsp), %xmm9
	mulsd	248(%rsp), %xmm9
	movsd	128(%rsp), %xmm10
	mulsd	240(%rsp), %xmm10
	subsd	%xmm10, %xmm9
	movsd	48(%rsp), %xmm10
	subsd	8(%rsp), %xmm10
	mulsd	168(%rsp), %xmm10
	addsd	%xmm10, %xmm9
	divsd	160(%rsp), %xmm9
	movsd	%xmm9, 8(%rcx)
	# v=2
	movsd	96(%rsp), %xmm9
	mulsd	248(%rsp), %xmm9
	movsd	136(%rsp), %xmm10
	mulsd	240(%rsp), %xmm10
	subsd	%xmm10, %xmm9
	movsd	56(%rsp), %xmm10
	subsd	16(%rsp), %xmm10
	mulsd	168(%rsp), %xmm10
	addsd	%xmm10, %xmm9
	divsd	160(%rsp), %xmm9
	movsd	%xmm9, 16(%rcx)
	# v=3
	movsd	104(%rsp), %xmm9
	mulsd	248(%rsp), %xmm9
	movsd	144(%rsp), %xmm10
	mulsd	240(%rsp), %xmm10
	subsd	%xmm10, %xmm9
	movsd	64(%rsp), %xmm10
	subsd	24(%rsp), %xmm10
	mulsd	168(%rsp), %xmm10
	addsd	%xmm10, %xmm9
	divsd	160(%rsp), %xmm9
	movsd	%xmm9, 24(%rcx)
	# v=4
	movsd	112(%rsp), %xmm9
	mulsd	248(%rsp), %xmm9
	movsd	152(%rsp), %xmm10
	mulsd	240(%rsp), %xmm10
	subsd	%xmm10, %xmm9
	movsd	72(%rsp), %xmm10
	subsd	32(%rsp), %xmm10
	mulsd	168(%rsp), %xmm10
	addsd	%xmm10, %xmm9
	divsd	160(%rsp), %xmm9
	movsd	%xmm9, 32(%rcx)
	jmp	.Lnext

.Lnon_hybrid:
	# if SL >= 0: F = FL
	movsd	240(%rsp), %xmm9
	xorpd	%xmm7, %xmm7
	ucomisd	%xmm7, %xmm9
	jb	.Lcompute_qs
	# SL >= 0: F = FL
	movsd	80(%rsp), %xmm7
	movsd	%xmm7, (%rcx)
	movsd	88(%rsp), %xmm7
	movsd	%xmm7, 8(%rcx)
	movsd	96(%rsp), %xmm7
	movsd	%xmm7, 16(%rcx)
	movsd	104(%rsp), %xmm7
	movsd	%xmm7, 24(%rcx)
	movsd	112(%rsp), %xmm7
	movsd	%xmm7, 32(%rcx)
	jmp	.Lnext

.Lcompute_qs:
	# qs = (rR * uR * (SR - uR) - rL * uL * (SL - uL) + pL - pR) / (rR * (SR - uR) - rL * (SL - uL))
	movsd	248(%rsp), %xmm7
	subsd	%xmm4, %xmm7		# SR - uR
	movsd	240(%rsp), %xmm8
	subsd	%xmm1, %xmm8		# SL - uL
	movsd	%xmm3, %xmm9
	mulsd	%xmm4, %xmm9
	mulsd	%xmm7, %xmm9
	movsd	%xmm0, %xmm10
	mulsd	%xmm1, %xmm10
	mulsd	%xmm8, %xmm10
	subsd	%xmm10, %xmm9
	addsd	%xmm2, %xmm9
	subsd	%xmm5, %xmm9
	movsd	%xmm3, %xmm10
	mulsd	%xmm7, %xmm10
	movsd	%xmm0, %xmm7
	mulsd	%xmm8, %xmm7
	subsd	%xmm7, %xmm10
	divsd	%xmm10, %xmm9
	movsd	%xmm9, 176(%rsp)	# qs

	# nL = SL - uL, dL = SL - qs, nR = SR - uR, dR = SR - qs
	movsd	240(%rsp), %xmm7
	subsd	%xmm1, %xmm7
	movsd	%xmm7, 184(%rsp)	# nL
	movsd	240(%rsp), %xmm7
	subsd	176(%rsp), %xmm7
	movsd	%xmm7, 192(%rsp)	# dL
	movsd	248(%rsp), %xmm7
	subsd	%xmm4, %xmm7
	movsd	%xmm7, 200(%rsp)	# nR
	movsd	248(%rsp), %xmm7
	subsd	176(%rsp), %xmm7
	movsd	%xmm7, 208(%rsp)	# dR

	# ps = rL * nL * (qs - uL) + pL
	movsd	176(%rsp), %xmm7
	subsd	%xmm1, %xmm7
	movsd	%xmm0, %xmm8
	mulsd	184(%rsp), %xmm8
	mulsd	%xmm7, %xmm8
	addsd	%xmm2, %xmm8
	movsd	%xmm8, 216(%rsp)	# ps

	# if qs >= 0: S = SL, U = UL, FF = FL
	movsd	176(%rsp), %xmm9
	xorpd	%xmm7, %xmm7
	ucomisd	%xmm7, %xmm9
	jb	.Lcheck_SR
	# qs >= 0
	movsd	240(%rsp), %xmm7		# S = SL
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
	movsd	%xmm8, 248(%rsp)
	# US[4] = UL[4] * nL / dL + (ps * qs - pL * uL) / dL
	movsd	32(%rsp), %xmm8
	mulsd	184(%rsp), %xmm8
	divsd	192(%rsp), %xmm8
	movsd	216(%rsp), %xmm7
	mulsd	176(%rsp), %xmm7
	movsd	%xmm2, %xmm9
	mulsd	%xmm1, %xmm9
	subsd	%xmm9, %xmm7
	divsd	192(%rsp), %xmm7
	addsd	%xmm7, %xmm8
	movsd	%xmm8, 256(%rsp)	# US[4]
	# F[v] = FL[v] + S * (US[v] - UL[v])
	movsd	224(%rsp), %xmm8
	subsd	0(%rsp), %xmm8
	mulsd	240(%rsp), %xmm8
	addsd	80(%rsp), %xmm8
	movsd	%xmm8, (%rcx)
	movsd	232(%rsp), %xmm8
	subsd	8(%rsp), %xmm8
	mulsd	240(%rsp), %xmm8
	addsd	88(%rsp), %xmm8
	movsd	%xmm8, 8(%rcx)
	movsd	240(%rsp), %xmm8
	subsd	16(%rsp), %xmm8
	mulsd	240(%rsp), %xmm8
	addsd	96(%rsp), %xmm8
	movsd	%xmm8, 16(%rcx)
	movsd	248(%rsp), %xmm8
	subsd	24(%rsp), %xmm8
	mulsd	240(%rsp), %xmm8
	addsd	104(%rsp), %xmm8
	movsd	%xmm8, 24(%rcx)
	movsd	256(%rsp), %xmm8
	subsd	32(%rsp), %xmm8
	mulsd	240(%rsp), %xmm8
	addsd	112(%rsp), %xmm8
	movsd	%xmm8, 32(%rcx)
	jmp	.Lnext

.Lcheck_SR:
	# if SR >= 0: S = SR, U = UR, FF = FR
	movsd	248(%rsp), %xmm9
	ucomisd	%xmm7, %xmm9
	jb	.Luse_FR
	# SR >= 0
	movsd	248(%rsp), %xmm7		# S = SR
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
	movsd	%xmm8, 248(%rsp)
	# US[4] = UR[4] * nR / dR + (ps * qs - pR * uR) / dR
	movsd	72(%rsp), %xmm8
	mulsd	200(%rsp), %xmm8
	divsd	208(%rsp), %xmm8
	movsd	216(%rsp), %xmm7
	mulsd	176(%rsp), %xmm7
	movsd	%xmm5, %xmm9
	mulsd	%xmm4, %xmm9
	subsd	%xmm9, %xmm7
	divsd	208(%rsp), %xmm7
	addsd	%xmm7, %xmm8
	movsd	%xmm8, 256(%rsp)	# US[4]
	# F[v] = FR[v] + S * (US[v] - UR[v])
	movsd	224(%rsp), %xmm8
	subsd	40(%rsp), %xmm8
	mulsd	248(%rsp), %xmm8
	addsd	120(%rsp), %xmm8
	movsd	%xmm8, (%rcx)
	movsd	232(%rsp), %xmm8
	subsd	48(%rsp), %xmm8
	mulsd	248(%rsp), %xmm8
	addsd	128(%rsp), %xmm8
	movsd	%xmm8, 8(%rcx)
	movsd	240(%rsp), %xmm8
	subsd	56(%rsp), %xmm8
	mulsd	248(%rsp), %xmm8
	addsd	136(%rsp), %xmm8
	movsd	%xmm8, 16(%rcx)
	movsd	248(%rsp), %xmm8
	subsd	64(%rsp), %xmm8
	mulsd	248(%rsp), %xmm8
	addsd	144(%rsp), %xmm8
	movsd	%xmm8, 24(%rcx)
	movsd	256(%rsp), %xmm8
	subsd	72(%rsp), %xmm8
	mulsd	248(%rsp), %xmm8
	addsd	152(%rsp), %xmm8
	movsd	%xmm8, 32(%rcx)
	jmp	.Lnext

.Luse_FR:
	# F = FR
	movsd	120(%rsp), %xmm7
	movsd	%xmm7, (%rcx)
	movsd	128(%rsp), %xmm7
	movsd	%xmm7, 8(%rcx)
	movsd	136(%rsp), %xmm7
	movsd	%xmm7, 16(%rcx)
	movsd	144(%rsp), %xmm7
	movsd	%xmm7, 24(%rcx)
	movsd	152(%rsp), %xmm7
	movsd	%xmm7, 32(%rcx)
	jmp	.Lnext

.Lnext:
	incq	%rax
	jmp	.Lloop

.Lend:
	addq	$264, %rsp
	popq	%r15
	popq	%r14
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_riemann, .-spark_riemann
	.section .note.GNU-stack,"",@progbits
