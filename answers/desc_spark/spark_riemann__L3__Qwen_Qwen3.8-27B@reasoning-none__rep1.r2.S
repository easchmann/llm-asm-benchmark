	.file	"spark_riemann.S"
	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10
	pushq	%r9
	pushq	%r8
	pushq	%rax
	subq	$512, %rsp

	# Arguments in System V:
	# rdi = n
	# rsi = qm
	# rdx = qp
	# rcx = shock
	# r8 = hybrid
	# [rbp+8+8] (after rbp, after pushed regs, at 8*9+8=80) = tiny? Let me recount.
	# After push rbp, then 8 pushq: total 9 pushes from original rsp.
	# Actually: push rbp (1), then push r15,r14,r13,r12,r11,r10,r9,r8 (8 more) = 9 total.
	# So rbp points to original rbp.
	# Arguments: 1st (n) was in rdi, 2nd (qm) rsi, 3rd (qp) rdx, 4th (shock) rcx,
	# 5th (hybrid) r8, 6th (tiny) in memory at [orig_rsp + 8]
	# orig_rsp = rbp + 8 (since we pushed rbp, rbp points to saved rbp, and orig rsp is one below)
	# Wait: push rbp makes rsp = orig_rsp - 8, and rbp = orig_rsp.
	# So orig_rsp = rbp.
	# tiny is at [orig_rsp + 8] = [rbp + 8]
	
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# qm
	movq	%rdx, %r14		# qp
	movq	%rcx, %r15		# shock
	movq	%r8, %r10		# hybrid
	movq	8(%rbp), %rax		# tiny
	movsd	%xmm0, %xmm14	# wait, tiny is in rax now, not xmm0. Let me reload.

	# Actually, tiny is a double passed on stack. Load it properly.
	movsd	8(%rbp), %xmm14	# tiny

	movq	$0, %r11		# loop counter f = 0 to n

.Lloop:
	cmpq	%r12, %r11
	jg	.Lend

	# f = r11
	# Left state: right-face of cell f-1, from qp.
	# qp[7*((f-1)+1) + v] = qp[7*f + v]
	# Right state: left-face of cell f, from qm.
	# qm[7*(f+1) + v]... wait, let me re-read.
	
	# qm[7*(i+1)+v] at the left face of cell i
	# qp[7*(i+1)+v] at the right face of cell i
	
	# For face f between cells f-1 and f:
	# Left state = right-face state of cell f-1 = qp[7*((f-1)+1)+v] = qp[7*f + v]
	# Right state = left-face state of cell f = qm[7*(f+1)+v]
	
	# Compute pointers
	movq	%r11, %rax
	imulq	$7, %rax
	imulq	$8, %rax		# 7 doubles * 8 bytes = 56 bytes per cell
	addq	%r14, %rax		# left state base in qp: qp + f*56
	movq	%r11, %rcx
	addq	$1, %rcx
	imulq	$7, %rcx
	imulq	$8, %rcx
	addq	%r13, %rcx		# right state base in qm: qm + (f+1)*56

	# Load left state: rhoL, uL, vL, wL, pL, gammaL, eL
	movsd	(%rax), %xmm0		# rhoL
	movsd	8(%rax), %xmm1		# uL
	movsd	16(%rax), %xmm2		# vL
	movsd	24(%rax), %xmm3		# wL
	movsd	32(%rax), %xmm4		# pL
	movsd	40(%rax), %xmm5		# gammaL
	movsd	48(%rax), %xmm6		# eL

	# Load right state: rhoR, uR, vR, wR, pR, gammaR, eR
	movsd	(%rcx), %xmm7		# rhoR
	movsd	8(%rcx), %xmm8		# uR
	movsd	16(%rcx), %xmm9		# vR
	movsd	24(%rcx), %xmm10		# wR
	movsd	32(%rcx), %xmm11		# pR
	movsd	40(%rcx), %xmm12		# gammaR
	movsd	48(%rcx), %xmm13		# eR

	# Check tiny condition: if any of rhoL, rhoR, pL, pR is > 0 but < tiny, flux = 0
	# "above 0 but below tiny" means 0 < x < tiny
	movapd	%xmm0, %xmm15
	andpd	%xmm15, %xmm15	# check sign bit for rhoL (positive if MSB=0)
	# Simpler: check 0 < rhoL < tiny
	movapd	%xmm0, %xmm15
	ucomisd	%xmm14, %xmm15	# tiny vs rhoL; if tiny < rhoL, rhoL >= tiny, ok
	jb	.Ltiny_check2	# if tiny < rhoL, rhoL is not < tiny, continue checking others
	jp	.Lzflux		# NaN, treat as zero flux? Actually problem says densities are positive
	movsd	%r14, %xmm15		# reload rhoL
	# Wait, I need to check 0 < x < tiny. Since problem says densities and pressures are positive,
	# I just need to check x < tiny.
	# Let me redo: check if 0 < x < tiny, i.e., x < tiny (since x > 0 is guaranteed)
	
.Ltiny_check1:
	movapd	%xmm0, %xmm15
	ucomisd	%xmm15, %xmm14	# rhoL < tiny?
	jb	.Lzflux
.Ltiny_check2:
	movapd	%xmm4, %xmm15
	ucomisd	%xmm15, %xmm14	# pL < tiny?
	jb	.Lzflux
	movapd	%xmm7, %xmm15
	ucomisd	%xmm15, %xmm14	# rhoR < tiny?
	jb	.Lzflux
	movapd	%xmm11, %xmm15
	ucomisd	%xmm15, %xmm14	# pR < tiny?
	jb	.Lzflux

	# Compute sound speeds
	# cL = sqrt(gammaL * pL / rhoL)
	movapd	%xmm5, %xmm15
	mulsd	%xmm4, %xmm15
	divsd	%xmm0, %xmm15
	sqrtsd	%xmm15, %xmm15

	# cR = sqrt(gammaR * pR / rhoR)
	movapd	%xmm12, %xmm16
	mulsd	%xmm11, %xmm16
	divsd	%xmm7, %xmm16
	sqrtsd	%xmm16, %xmm16

	# SL = min(uL - cL, uR - cR)
	movapd	%xmm1, %xmm17
	subsd	%xmm15, %xmm17		# uL - cL
	movapd	%xmm8, %xmm18
	subsd	%xmm16, %xmm18		# uR - cR
	ucomisd	%xmm17, %xmm18
	jbe	.Lsl_ok
	movapd	%xmm18, %xmm17
.Lsl_ok:
	# SL is in xmm17

	# SR = max(uL + cL, uR + cR)
	movapd	%xmm1, %xmm18
	addsd	%xmm15, %xmm18		# uL + cL
	movapd	%xmm8, %xmm19
	addsd	%xmm16, %xmm19		# uR + cR
	ucomisd	%xmm18, %xmm19
	jbe	.Lsr_ok
	movapd	%xmm19, %xmm18
.Lsr_ok:
	# SR is in xmm18

	# Compute total energies
	# EL = 0.5 * rhoL * (uL^2 + vL^2 + wL^2) + eL
	movapd	%xmm1, %xmm19
	mulsd	%xmm19, %xmm19
	movapd	%xmm2, %xmm20
	mulsd	%xmm20, %xmm20
	addsd	%xmm20, %xmm19
	movapd	%xmm3, %xmm20
	mulsd	%xmm20, %xmm20
	addsd	%xmm20, %xmm19
	movapd	%xmm0, %xmm20
	mulsd	%xmm19, %xmm20
	movsd	$0.5, %xmm21
	mulsd	%xmm21, %xmm20
	addsd	%xmm6, %xmm20		# EL in xmm20

	# ER = 0.5 * rhoR * (uR^2 + vR^2 + wR^2) + eR
	movapd	%xmm8, %xmm22
	mulsd	%xmm22, %xmm22
	movapd	%xmm9, %xmm23
	mulsd	%xmm23, %xmm23
	addsd	%xmm23, %xmm22
	movapd	%xmm10, %xmm23
	mulsd	%xmm23, %xmm23
	addsd	%xmm23, %xmm22
	movapd	%xmm7, %xmm23
	mulsd	%xmm22, %xmm23
	mulsd	%xmm21, %xmm23
	addsd	%xmm13, %xmm23		# ER in xmm23

	# Compute conserved vectors
	# FL = [rhoL, rhoL*uL, rhoL*vL, rhoL*wL, EL]
	movapd	%xmm0, %xmm24		# FL[0] = rhoL
	movapd	%xmm0, %xmm25
	mulsd	%xmm1, %xmm25		# FL[1] = rhoL*uL
	movapd	%xmm0, %xmm26
	mulsd	%xmm2, %xmm26		# FL[2] = rhoL*vL
	movapd	%xmm0, %xmm27
	mulsd	%xmm3, %xmm27		# FL[3] = rhoL*wL
	movapd	%xmm20, %xmm28		# FL[4] = EL

	# FR = [rhoR, rhoR*uR, rhoR*vR, rhoR*wR, ER]
	movapd	%xmm7, %xmm29		# FR[0] = rhoR
	movapd	%xmm7, %xmm30
	mulsd	%xmm8, %xmm30		# FR[1] = rhoR*uR
	movapd	%xmm7, %xmm31
	mulsd	%xmm9, %xmm31		# FR[2] = rhoR*vR
	movapd	%xmm7, %xmm32
	mulsd	%xmm10, %xmm32		# FR[3] = rhoR*wR
	movapd	%xmm23, %xmm33		# FR[4] = ER

	# Compute physical fluxes
	# fL = [rhoL*uL, rhoL*uL^2 + pL, rhoL*uL*vL, rhoL*uL*wL, (EL + pL)*uL]
	movapd	%xmm25, %xmm34		# fL[0] = rhoL*uL
	movapd	%xmm25, %xmm35
	mulsd	%xmm1, %xmm35
	addsd	%xmm4, %xmm35		# fL[1] = rhoL*uL^2 + pL
	movapd	%xmm25, %xmm36
	mulsd	%xmm2, %xmm36		# fL[2] = rhoL*uL*vL
	movapd	%xmm25, %xmm37
	mulsd	%xmm3, %xmm37		# fL[3] = rhoL*uL*wL
	movapd	%xmm20, %xmm38
	addsd	%xmm4, %xmm38
	mulsd	%xmm1, %xmm38		# fL[4] = (EL + pL)*uL

	# fR = [rhoR*uR, rhoR*uR^2 + pR, rhoR*uR*vR, rhoR*uR*wR, (ER + pR)*uR]
	movapd	%xmm30, %xmm39		# fR[0] = rhoR*uR
	movapd	%xmm30, %xmm40
	mulsd	%xmm8, %xmm40
	addsd	%xmm11, %xmm40		# fR[1] = rhoR*uR^2 + pR
	movapd	%xmm30, %xmm41
	mulsd	%xmm9, %xmm41		# fR[2] = rhoR*uR*vR
	movapd	%xmm30, %xmm42
	mulsd	%xmm10, %xmm42		# fR[3] = rhoR*uR*wR
	movapd	%xmm23, %xmm43
	addsd	%xmm11, %xmm43
	mulsd	%xmm8, %xmm43		# fR[4] = (ER + pR)*uR

	# Check hybrid and shock flags
	testq	%r10, %r10
	jz	.Ldo_hllc

	# Check shock[f-1] and shock[f]
	movq	%r11, %rax
	leaq	1(%rax), %rcx		# shock index for cell f-1 is (f-1)+1 = f
	movq	(%r15,%rcx,8), %rax
	testq	%rax, %rax
	jnz	.Ldo_hlle
	movq	%r11, %rax
	movq	(%r15,%rax,8), %rax	# shock index for cell f is f+1, wait...
	# shock[i+1] for cell i. For cell f, shock index is f+1.
	# I already have rcx = f+1 from above, so shock[f+1] is at r15 + (f+1)*8
	# Let me reload: shock[f-1] is shock[f] (since (f-1)+1=f), shock[f] is shock[f+1]
	movq	%r11, %rcx
	movq	(%r15,%rcx,8), %rcx		# shock[f]
	testq	%rcx, %rcx
	jz	.Ldo_hllc

.Ldo_hlle:
	# HLLE flux
	# If SL > 0, use fL
	movapd	%xmm17, %xmm44
	ucomisd	%xmm44, %xmm44	# check if SL is NaN? No, just compare SL > 0
	# Use comparison with 0
	movsd	$0.0, %xmm44
	ucomisd	%xmm44, %xmm17	# 0 < SL?
	jb	.Lhlle_left
	jp	.Lhlle_left		# if NaN, treat as > 0 (unlikely)

	# If SR < 0, use fR
	movsd	$0.0, %xmm44
	ucomisd	%xmm44, %xmm18	# 0 < SR?
	jbe	.Lhlle_right

	# Middle: (SR*fL - SL*fR + SR*SL*(FR - FL)) / (SR - SL)
	movsd	$0.0, %xmm44
	# Compute SR - SL
	movapd	%xmm18, %xmm45
	subsd	%xmm17, %xmm45		# SR - SL

	# SR * SL
	movapd	%xmm18, %xmm46
	mulsd	%xmm17, %xmm46		# SR * SL

	# Compute for each component
	# flux = (SR*fL[i] - SL*fR[i] + SR*SL*(FR[i] - FL[i])) / (SR - SL)

	# Component 0
	movapd	%xmm18, %xmm47
	mulsd	%xmm34, %xmm47		# SR * fL[0]
	movapd	%xmm17, %xmm48
	mulsd	%xmm39, %xmm48		# SL * fR[0]
	subsd	%xmm48, %xmm47		# SR*fL[0] - SL*fR[0]
	movapd	%xmm29, %xmm49
	subsd	%xmm24, %xmm49		# FR[0] - FL[0]
	mulsd	%xmm46, %xmm49		# SR*SL * (FR[0]-FL[0])
	addsd	%xmm49, %xmm47		# sum
	divsd	%xmm45, %xmm47		# divide by (SR-SL)

	# Component 1
	movapd	%xmm18, %xmm50
	mulsd	%xmm35, %xmm50		# SR * fL[1]
	movapd	%xmm17, %xmm51
	mulsd	%xmm40, %xmm51		# SL * fR[1]
	subsd	%xmm51, %xmm50		# SR*fL[1] - SL*fR[1]
	movapd	%xmm30, %xmm52
	subsd	%xmm25, %xmm52		# FR[1] - FL[1]
	mulsd	%xmm46, %xmm52		# SR*SL * (FR[1]-FL[1])
	addsd	%xmm52, %xmm50
	divsd	%xmm45, %xmm50

	# Component 2
	movapd	%xmm18, %xmm53
	mulsd	%xmm36, %xmm53		# SR * fL[2]
	movapd	%xmm17, %xmm54
	mulsd	%xmm41, %xmm54		# SL * fR[2]
	subsd	%xmm54, %xmm53
	movapd	%xmm31, %xmm55
	subsd	%xmm26, %xmm55		# FR[2] - FL[2]
	mulsd	%xmm46, %xmm55
	addsd	%xmm55, %xmm53
	divsd	%xmm45, %xmm53

	# Component 3
	movapd	%xmm18, %xmm56
	mulsd	%xmm37, %xmm56		# SR * fL[3]
	movapd	%xmm17, %xmm57
	mulsd	%xmm42, %xmm57		# SL * fR[3]
	subsd	%xmm57, %xmm56
	movapd	%xmm32, %xmm58
	subsd	%xmm27, %xmm58		# FR[3] - FL[3]
	mulsd	%xmm46, %xmm58
	addsd	%xmm58, %xmm56
	divsd	%xmm45, %xmm56

	# Component 4
	movapd	%xmm18, %xmm59
	mulsd	%xmm38, %xmm59		# SR * fL[4]
	movapd	%xmm17, %xmm60
	mulsd	%xmm43, %xmm60		# SL * fR[4]
	subsd	%xmm60, %xmm59
	movapd	%xmm33, %xmm61
	subsd	%xmm28, %xmm61		# FR[4] - FL[4]
	mulsd	%xmm46, %xmm61
	addsd	%xmm61, %xmm59
	divsd	%xmm45, %xmm59

	# Store to flux
	movq	%r11, %rax
	imulq	$5, %rax
	imulq	$8, %rax
	addq	%rsi, %rax		# wait, flux pointer was in r9, which I saved to r10? No, r10 is hybrid.
	# I need to save flux pointer. Let me reload from stack or use a different register.
	# I'll use the original r9 which I pushed. Let me use a different approach.
	# Actually, I should have saved flux pointer early. Let me fix this by using rbp-relative access.
	# The flux pointer is the 7th argument, at [orig_rsp + 48] = [rbp + 48]
	# Wait: 6 arguments use registers, 7th (flux) is on stack at [orig_rsp + 8 + 8*5] = [orig_rsp + 48]
	# orig_rsp = rbp, so flux is at [rbp + 48]
	# But I overwrote rbp? No, I saved rbp on stack.
	# Let me just load flux pointer from stack.
	movq	48(%rbp), %r8		# flux pointer

	movq	%r11, %rax
	imulq	$5, %rax
	imulq	$8, %rax
	addq	%r8, %rax

	movsd	%xmm47, (%rax)
	movsd	%xmm50, 8(%rax)
	movsd	%xmm53, 16(%rax)
	movsd	%xmm56, 24(%rax)
	movsd	%xmm59, 32(%rax)
	jmp	.Lnext

.Lhlle_left:
	# Use fL
	movq	48(%rbp), %r8
	movq	%r11, %rax
	imulq	$5, %rax
	imulq	$8, %rax
	addq	%r8, %rax
	movsd	%xmm34, (%rax)
	movsd	%xmm35, 8(%rax)
	movsd	%xmm36, 16(%rax)
	movsd	%xmm37, 24(%rax)
	movsd	%xmm38, 32(%rax)
	jmp	.Lnext

.Lhlle_right:
	# Use fR
	movq	48(%rbp), %r8
	movq	%r11, %rax
	imulq	$5, %rax
	imulq	$8, %rax
	addq	%r8, %rax
	movsd	%xmm39, (%rax)
	movsd	%xmm40, 8(%rax)
	movsd	%xmm41, 16(%rax)
	movsd	%xmm42, 24(%rax)
	movsd	%xmm43, 32(%rax)
	jmp	.Lnext

.Ldo_hllc:
	# HLLC
	# If SL >= 0, use fL
	movsd	$0.0, %xmm44
	ucomisd	%xmm44, %xmm17	# 0 <= SL?
	jbe	.Lhllc_left

	# SL < 0, compute qs
	# qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
	
	# Compute SR - uR
	movapd	%xmm18, %xmm45
	subsd	%xmm8, %xmm45		# SR - uR
	# Compute SL - uL
	movapd	%xmm17, %xmm46
	subsd	%xmm1, %xmm46		# SL - uL

	# rhoR * uR * (SR - uR)
	movapd	%xmm30, %xmm47		# rhoR*uR
	mulsd	%xmm45, %xmm47		# * (SR-uR)
	# rhoL * uL * (SL - uL)
	movapd	%xmm25, %xmm48		# rhoL*uL
	mulsd	%xmm46, %xmm48		# * (SL-uL)
	subsd	%xmm48, %xmm47		# rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL)
	movapd	%xmm4, %xmm49
	subsd	%xmm11, %xmm49		# pL - pR
	addsd	%xmm49, %xmm47		# numerator

	# Denominator: rhoR*(SR-uR) - rhoL*(SL-uL)
	movapd	%xmm7, %xmm50
	mulsd	%xmm45, %xmm50		# rhoR*(SR-uR)
	movapd	%xmm0, %xmm51
	mulsd	%xmm46, %xmm51		# rhoL*(SL-uL)
	subsd	%xmm51, %xmm50		# denominator

	divsd	%xmm50, %xmm47		# qs in xmm47

	# Check if qs >= 0
	movsd	$0.0, %xmm44
	ucomisd	%xmm44, %xmm47	# 0 <= qs?
	jbe	.Lhllc_left_side

	# qs < 0, check if SR >= 0
	ucomisd	%xmm44, %xmm18	# 0 <= SR?
	jbe	.Lhllc_right_side

	# SR < 0, use fR
.Lhllc_right:
	movq	48(%rbp), %r8
	movq	%r11, %rax
	imulq	$5, %rax
	imulq	$8, %rax
	addq	%r8, %rax
	movsd	%xmm39, (%rax)
	movsd	%xmm40, 8(%rax)
	movsd	%xmm41, 16(%rax)
	movsd	%xmm42, 24(%rax)
	movsd	%xmm43, 32(%rax)
	jmp	.Lnext

.Lhllc_left:
	# SL >= 0, use fL
	movq	48(%rbp), %r8
	movq	%r11, %rax
	imulq	$5, %rax
	imulq	$8, %rax
	addq	%r8, %rax
	movsd	%xmm34, (%rax)
	movsd	%xmm35, 8(%rax)
	movsd	%xmm36, 16(%rax)
	movsd	%xmm37, 24(%rax)
	movsd	%xmm38, 32(%rax)
	jmp	.Lnext

.Lhllc_left_side:
	# qs >= 0, use left side with S = SL
	movapd	%xmm17, %xmm52		# S = SL
	movapd	%xmm1, %xmm53		# u = uL
	movapd	%xmm0, %xmm54		# rho = rhoL
	movapd	%xmm2, %xmm55		# v = vL
	movapd	%xmm3, %xmm56		# w = wL
	movapd	%xmm20, %xmm57		# E = EL
	movapd	%xmm4, %xmm58		# p = pL
	jmp	.Lhllc_compute_star

.Lhllc_right_side:
	# qs < 0, SR >= 0, use right side with S = SR
	movapd	%xmm18, %xmm52		# S = SR
	movapd	%xmm8, %xmm53		# u = uR
	movapd	%xmm7, %xmm54		# rho = rhoR
	movapd	%xmm9, %xmm55		# v = vR
	movapd	%xmm10, %xmm56		# w = wR
	movapd	%xmm23, %xmm57		# E = ER
	movapd	%xmm11, %xmm58		# p = pR

.Lhllc_compute_star:
	# Compute ps = rho*(S-u)*(qs-u) + p
	# S - u
	subsd	%xmm53, %xmm52		# S - u, in xmm52 (but we need S-u and S-qs)
	# Let me use more registers
	movapd	%xmm52, %xmm59		# save S
	subsd	%xmm53, %xmm52		# S - u

	# qs - u
	movapd	%xmm47, %xmm60
	subsd	%xmm53, %xmm60		# qs - u

	# S - qs
	movapd	%xmm59, %xmm61
	subsd	%xmm47, %xmm61		# S - qs

	# ps = rho * (S-u) * (qs-u) + p
	movapd	%xmm54, %xmm62
	mulsd	%xmm52, %xmm62		# rho * (S-u)
	mulsd	%xmm60, %xmm62		# * (qs-u)
	addsd	%xmm58, %xmm62		# + p = ps

	# r = (S - u) / (S - qs)
	movapd	%xmm52, %xmm63
	divsd	%xmm61, %xmm63		# r

	# Star state:
	# Qs[0] = rho * r
	movapd	%xmm54, %xmm64
	mulsd	%xmm63, %xmm64

	# Qs[1] = rho * r * qs
	movapd	%xmm64, %xmm65
	mulsd	%xmm47, %xmm65		# * qs

	# Qs[2] = rho * v * r
	movapd	%xmm54, %xmm66
	mulsd	%xmm55, %xmm66		# rho * v
	mulsd	%xmm63, %xmm66		# * r

	# Qs[3] = rho * w * r
	movapd	%xmm54, %xmm67
	mulsd	%xmm56, %xmm67		# rho * w
	mulsd	%xmm63, %xmm67		# * r

	# Qs[4] = E * r + (ps * qs - p * u) / (S - qs)
	movapd	%xmm57, %xmm68
	mulsd	%xmm63, %xmm68		# E * r
	movapd	%xmm62, %xmm69
	mulsd	%xmm47, %xmm69		# ps * qs
	movapd	%xmm58, %xmm70
	mulsd	%xmm53, %xmm70		# p * u
	subsd	%xmm70, %xmm69		# ps*qs - p*u
	divsd	%xmm61, %xmm69		# / (S-qs)
	addsd	%xmm69, %xmm68		# + E*r = Qs[4]

	# Now compute physical flux on this side
	# f = [rho*u, rho*u^2 + p, rho*u*v, rho*u*w, (E+p)*u]
	movapd	%xmm54, %xmm71
	mulsd	%xmm53, %xmm71		# rho*u
	movapd	%xmm71, %xmm72
	mulsd	%xmm53, %xmm72
	addsd	%xmm58, %xmm72		# rho*u^2 + p
	movapd	%xmm71, %xmm73
	mulsd	%xmm55, %xmm73		# rho*u*v
	movapd	%xmm71, %xmm74
	mulsd	%xmm56, %xmm74		# rho*u*w
	movapd	%xmm57, %xmm75
	addsd	%xmm58, %xmm75
	mulsd	%xmm53, %xmm75		# (E+p)*u

	# flux = f + S * (Qs - Q)
	# Q = [rho, rho*u, rho*v, rho*w, E]
	# S * (Qs[0] - rho)
	movapd	%xmm64, %xmm76
	subsd	%xmm54, %xmm76		# Qs[0] - rho
	mulsd	%xmm59, %xmm76		# * S
	addsd	%xmm71, %xmm76		# + f[0] = flux[0]

	# S * (Qs[1] - rho*u)
	movapd	%xmm65, %xmm77
	subsd	%xmm71, %xmm77		# Qs[1] - rho*u
	mulsd	%xmm59, %xmm77
	addsd	%xmm72, %xmm77		# + f[1] = flux[1]

	# S * (Qs[2] - rho*v)
	movapd	%xmm54, %xmm78
	mulsd	%xmm55, %xmm78		# rho*v
	movapd	%xmm66, %xmm79
	subsd	%xmm78, %xmm79
	mulsd	%xmm59, %xmm79
	addsd	%xmm73, %xmm79		# + f[2] = flux[2]

	# S * (Qs[3] - rho*w)
	movapd	%xmm54, %xmm80
	mulsd	%xmm56, %xmm80		# rho*w
	movapd	%xmm67, %xmm81
	subsd	%xmm80, %xmm81
	mulsd	%xmm59, %xmm81
	addsd	%xmm74, %xmm81		# + f[3] = flux[3]

	# S * (Qs[4] - E)
	movapd	%xmm68, %xmm82
	subsd	%xmm57, %xmm82
	mulsd	%xmm59, %xmm82
	addsd	%xmm75, %xmm82		# + f[4] = flux[4]

	# Store to flux
	movq	48(%rbp), %r8
	movq	%r11, %rax
	imulq	$5, %rax
	imulq	$8, %rax
	addq	%r8, %rax
	movsd	%xmm76, (%rax)
	movsd	%xmm77, 8(%rax)
	movsd	%xmm79, 16(%rax)
	movsd	%xmm81, 24(%rax)
	movsd	%xmm82, 32(%rax)
	jmp	.Lnext

.Lzflux:
	# All flux components are zero
	movq	48(%rbp), %r8
	movq	%r11, %rax
	imulq	$5, %rax
	imulq	$8, %rax
	addq	%r8, %rax
	movsd	$0.0, (%rax)
	movsd	$0.0, 8(%rax)
	movsd	$0.0, 16(%rax)
	movsd	$0.0, 24(%rax)
	movsd	$0.0, 32(%rax)

.Lnext:
	incl	%r11
	jmp	.Lloop

.Lend:
	addq	$512, %rsp
	popl	%rax
	popl	%r8
	popl	%r9
	popl	%r10
	popl	%r11
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	leave
	ret

.size	spark_riemann, .-spark_riemann
