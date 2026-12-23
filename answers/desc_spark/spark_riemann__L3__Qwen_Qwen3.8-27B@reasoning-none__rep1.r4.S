	.file	"spark_riemann.S"
	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r15
	pushq	%r14
	pushq	%r13
	pushq	%r12
	pushq	%r11
	pushq	%r10

	# Arguments (System V AMD64):
	# rdi = n
	# rsi = qm
	# rdx = qp
	# rcx = shock
	# r8  = hybrid
	# r9  = tiny
	# r10 = flux

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# qm
	movq	%rdx, %r14		# qp
	movq	%rcx, %r11		# shock
	movq	%r8,  %r10		# hybrid
	movq	%r10, %rbx		# flux pointer (save in callee-saved)
	movsd	(%r9), %xmm15	# tiny

	movq	$0, %rcx		# f = 0

.Lloop_start:
	cmpq	%r12, %rcx
	jg	.Lloop_end

	# Face f is between cell f-1 and cell f
	# Left state  = right-face of cell f-1 = qp at offset (f-1)*7 + 1 = f*7 - 6 doubles
	# Wait: qm/qp hold n+2 cells numbered -1 to n, 7 doubles per cell.
	# Cell i variable v: qm[7*(i+1)+v] at left face, qp[7*(i+1)+v] at right face.
	# Face f lies between cells f-1 and f.
	# Left of face f = right-face state of cell f-1 = qp[7*((f-1)+1)+v] = qp[7*f+v]
	# Right of face f = left-face state of cell f = qm[7*(f+1)+v]
	#
	# So left state base = qp + f*56
	# Right state base = qm + (f+1)*56

	movq	%rcx, %rax
	imulq	$56, %rax
	addq	%r14, %rax		# left state pointer (qp + f*56)

	movq	%rcx, %r8
	addq	$1, %r8
	imulq	$56, %r8
	addq	%r13, %r8		# right state pointer (qm + (f+1)*56)

	# Load left state: rho, u, v, w, p, gamma, e
	movsd	(%rax),    %xmm0
	movsd	8(%rax),   %xmm1
	movsd	16(%rax),  %xmm2
	movsd	24(%rax),  %xmm3
	movsd	32(%rax),  %xmm4
	movsd	40(%rax),  %xmm5
	movsd	48(%rax),  %xmm6

	# Load right state
	movsd	(%r8),     %xmm7
	movsd	8(%r8),    %xmm8
	movsd	16(%r8),   %xmm9
	movsd	24(%r8),   %xmm10
	movsd	32(%r8),   %xmm11
	movsd	40(%r8),   %xmm12
	movsd	48(%r8),   %xmm13

	# Check if any density or pressure is in (0, tiny)
	# Densities and pressures are positive, so just check < tiny
	movsd	%xmm15, %xmm16
	ucomisd	%xmm0, %xmm16
	jb	.Lzero_flux
	ucomisd	%xmm4, %xmm16
	jb	.Lzero_flux
	ucomisd	%xmm7, %xmm16
	jb	.Lzero_flux
	ucomisd	%xmm11, %xmm16
	jb	.Lzero_flux

	# Sound speeds: cL = sqrt(gammaL * pL / rhoL), cR = sqrt(gammaR * pR / rhoR)
	mulsd	%xmm4, %xmm5	# gammaL * pL
	divsd	%xmm0, %xmm5	# / rhoL
	sqrtsd	%xmm5, %xmm5	# cL in xmm5

	mulsd	%xmm11, %xmm12	# gammaR * pR
	divsd	%xmm7, %xmm12	# / rhoR
	sqrtsd	%xmm12, %xmm12	# cR in xmm12

	# SL = min(uL - cL, uR - cR)
	movapd	%xmm1, %xmm16
	subsd	%xmm5, %xmm16	# uL - cL
	movapd	%xmm8, %xmm17
	subsd	%xmm12, %xmm17	# uR - cR
	ucomisd	%xmm16, %xmm17
	jbe	.Lsl_done
	movapd	%xmm17, %xmm16
.Lsl_done:
	# SL in xmm16

	# SR = max(uL + cL, uR + cR)
	movapd	%xmm1, %xmm17
	addsd	%xmm5, %xmm17	# uL + cL
	movapd	%xmm8, %xmm18
	addsd	%xmm12, %xmm18	# uR + cR
	ucomisd	%xmm17, %xmm18
	jbe	.Lsr_done
	movapd	%xmm18, %xmm17
.Lsr_done:
	# SR in xmm17

	# Total energies: E = 0.5*rho*(u^2+v^2+w^2) + e
	# Left: EL
	movapd	%xmm1, %xmm18
	mulsd	%xmm18, %xmm18	# uL^2
	movapd	%xmm2, %xmm19
	mulsd	%xmm19, %xmm19	# vL^2
	addsd	%xmm19, %xmm18
	movapd	%xmm3, %xmm19
	mulsd	%xmm19, %xmm19	# wL^2
	addsd	%xmm19, %xmm18
	mulsd	%xmm0, %xmm18	# rhoL * (u^2+v^2+w^2)
	movsd	$0.5, %xmm19
	mulsd	%xmm19, %xmm18	# 0.5 * ...
	addsd	%xmm6, %xmm18	# EL in xmm18

	# Right: ER
	movapd	%xmm8, %xmm19
	mulsd	%xmm19, %xmm19
	movapd	%xmm9, %xmm20
	mulsd	%xmm20, %xmm20
	addsd	%xmm20, %xmm19
	movapd	%xmm10, %xmm20
	mulsd	%xmm20, %xmm20
	addsd	%xmm20, %xmm19
	mulsd	%xmm7, %xmm19
	movsd	$0.5, %xmm20
	mulsd	%xmm20, %xmm19
	addsd	%xmm13, %xmm19	# ER in xmm19

	# Conserved vectors: Q = (rho, rho*u, rho*v, rho*w, E)
	# Left: Q_L
	movapd	%xmm0, %xmm20	# Q_L[0] = rhoL
	movapd	%xmm0, %xmm21
	mulsd	%xmm1, %xmm21	# Q_L[1] = rhoL*uL
	movapd	%xmm0, %xmm22
	mulsd	%xmm2, %xmm22	# Q_L[2] = rhoL*vL
	movapd	%xmm0, %xmm23
	mulsd	%xmm3, %xmm23	# Q_L[3] = rhoL*wL
	movapd	%xmm18, %xmm24	# Q_L[4] = EL

	# Right: Q_R
	movapd	%xmm7, %xmm25	# Q_R[0] = rhoR
	movapd	%xmm7, %xmm26
	mulsd	%xmm8, %xmm26	# Q_R[1] = rhoR*uR
	movapd	%xmm7, %xmm27
	mulsd	%xmm9, %xmm27	# Q_R[2] = rhoR*vR
	movapd	%xmm7, %xmm28
	mulsd	%xmm10, %xmm28	# Q_R[3] = rhoR*wR
	movapd	%xmm19, %xmm29	# Q_R[4] = ER

	# Physical fluxes: F = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)
	# Left: F_L
	movapd	%xmm21, %xmm30	# F_L[0] = rhoL*uL
	movapd	%xmm21, %xmm31
	mulsd	%xmm1, %xmm31
	addsd	%xmm4, %xmm31	# F_L[1] = rhoL*uL^2 + pL
	movapd	%xmm21, %xmm32
	mulsd	%xmm2, %xmm32	# F_L[2] = rhoL*uL*vL
	movapd	%xmm21, %xmm33
	mulsd	%xmm3, %xmm33	# F_L[3] = rhoL*uL*wL
	movapd	%xmm18, %xmm34
	addsd	%xmm4, %xmm34
	mulsd	%xmm1, %xmm34	# F_L[4] = (EL+pL)*uL

	# Right: F_R
	movapd	%xmm26, %xmm35	# F_R[0] = rhoR*uR
	movapd	%xmm26, %xmm36
	mulsd	%xmm8, %xmm36
	addsd	%xmm11, %xmm36	# F_R[1] = rhoR*uR^2 + pR
	movapd	%xmm26, %xmm37
	mulsd	%xmm9, %xmm37	# F_R[2] = rhoR*uR*vR
	movapd	%xmm26, %xmm38
	mulsd	%xmm10, %xmm38	# F_R[3] = rhoR*uR*wR
	movapd	%xmm19, %xmm39
	addsd	%xmm11, %xmm39
	mulsd	%xmm8, %xmm39	# F_R[4] = (ER+pR)*uR

	# Check hybrid mode
	testq	%r10, %r10
	jz	.Ldo_hllc

	# Check shock flags: shock[f] (cell f-1) and shock[f+1] (cell f)
	movq	(%r11,%rcx,8), %rax
	orq	$0, %rax
	jnz	.Luse_hlle
	movq	(%r11,%rcx,8), %rax  # placeholder, need f+1
	# Actually: shock[i+1] is for cell i. Cell f-1 has index f in shock array (since i+1=f when i=f-1).
	# Cell f has index f+1 in shock array.
	# So check shock[f] and shock[f+1].
	# I already loaded shock[f] above (offset rcx*8). Let me redo:
	movq	(%r11,%rcx,8), %rax
	testq	%rax, %rax
	jnz	.Luse_hlle
	movq	1(%rcx), %rax  # wrong, let me use proper addressing
	# shock[f+1] = *(shock + f + 1)
	lea	(%r11,%rcx,8), %r8
	addq	$8, %r8
	movq	(%r8), %rax
	testq	%rax, %rax
	jz	.Ldo_hllc

.Luse_hlle:
	# HLLE
	movsd	$0.0, %xmm40
	ucomisd	%xmm40, %xmm16
	jbe	.Lhlle_mid
	# SL > 0: use F_L
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	%xmm30, (%rax)
	movsd	%xmm31, 8(%rax)
	movsd	%xmm32, 16(%rax)
	movsd	%xmm33, 24(%rax)
	movsd	%xmm34, 32(%rax)
	jmp	.Lnext_face

.Lhlle_mid:
	# Check if SR < 0
	ucomisd	%xmm40, %xmm17
	jb	.Lhlle_right
	# SL <= 0 and SR >= 0: HLLE formula
	# flux = (SR*F_L - SL*F_R + SR*SL*(Q_R - Q_L)) / (SR - SL)
	movapd	%xmm17, %xmm41	# SR
	subsd	%xmm16, %xmm41	# SR - SL
	movapd	%xmm17, %xmm42
	mulsd	%xmm16, %xmm42	# SR * SL

	# Component 0: (SR*F_L[0] - SL*F_R[0] + SR*SL*(Q_R[0]-Q_L[0])) / (SR-SL)
	movapd	%xmm17, %xmm43
	mulsd	%xmm30, %xmm43	# SR * F_L[0]
	movapd	%xmm16, %xmm44
	mulsd	%xmm35, %xmm44	# SL * F_R[0]
	subsd	%xmm44, %xmm43
	movapd	%xmm25, %xmm45
	subsd	%xmm20, %xmm45	# Q_R[0] - Q_L[0]
	mulsd	%xmm42, %xmm45	# SR*SL*(...)
	addsd	%xmm45, %xmm43
	divsd	%xmm41, %xmm43

	# Component 1
	movapd	%xmm17, %xmm44
	mulsd	%xmm31, %xmm44
	movapd	%xmm16, %xmm45
	mulsd	%xmm36, %xmm45
	subsd	%xmm45, %xmm44
	movapd	%xmm26, %xmm46
	subsd	%xmm21, %xmm46
	mulsd	%xmm42, %xmm46
	addsd	%xmm46, %xmm44
	divsd	%xmm41, %xmm44

	# Component 2
	movapd	%xmm17, %xmm45
	mulsd	%xmm32, %xmm45
	movapd	%xmm16, %xmm46
	mulsd	%xmm37, %xmm46
	subsd	%xmm46, %xmm45
	movapd	%xmm27, %xmm47
	subsd	%xmm22, %xmm47
	mulsd	%xmm42, %xmm47
	addsd	%xmm47, %xmm45
	divsd	%xmm41, %xmm45

	# Component 3
	movapd	%xmm17, %xmm46
	mulsd	%xmm33, %xmm46
	movapd	%xmm16, %xmm47
	mulsd	%xmm38, %xmm47
	subsd	%xmm47, %xmm46
	movapd	%xmm28, %xmm48
	subsd	%xmm23, %xmm48
	mulsd	%xmm42, %xmm48
	addsd	%xmm48, %xmm46
	divsd	%xmm41, %xmm46

	# Component 4
	movapd	%xmm17, %xmm47
	mulsd	%xmm34, %xmm47
	movapd	%xmm16, %xmm48
	mulsd	%xmm39, %xmm48
	subsd	%xmm48, %xmm47
	movapd	%xmm29, %xmm49
	subsd	%xmm24, %xmm49
	mulsd	%xmm42, %xmm49
	addsd	%xmm49, %xmm47
	divsd	%xmm41, %xmm47

	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	%xmm43, (%rax)
	movsd	%xmm44, 8(%rax)
	movsd	%xmm45, 16(%rax)
	movsd	%xmm46, 24(%rax)
	movsd	%xmm47, 32(%rax)
	jmp	.Lnext_face

.Lhlle_right:
	# SR < 0: use F_R
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	%xmm35, (%rax)
	movsd	%xmm36, 8(%rax)
	movsd	%xmm37, 16(%rax)
	movsd	%xmm38, 24(%rax)
	movsd	%xmm39, 32(%rax)
	jmp	.Lnext_face

.Ldo_hllc:
	# HLLC
	movsd	$0.0, %xmm40
	ucomisd	%xmm40, %xmm16
	jbe	.Lhllc_left
	# SL >= 0: use F_L
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	%xmm30, (%rax)
	movsd	%xmm31, 8(%rax)
	movsd	%xmm32, 16(%rax)
	movsd	%xmm33, 24(%rax)
	movsd	%xmm34, 32(%rax)
	jmp	.Lnext_face

.Lhllc_left:
	# SL < 0
	# qs = (rhoR*uR*(SR-uR) - rhoL*uL*(SL-uL) + pL - pR) / (rhoR*(SR-uR) - rhoL*(SL-uL))
	movapd	%xmm17, %xmm41
	subsd	%xmm8, %xmm41	# SR - uR
	movapd	%xmm16, %xmm42
	subsd	%xmm1, %xmm42	# SL - uL

	movapd	%xmm26, %xmm43	# rhoR*uR
	mulsd	%xmm41, %xmm43	# rhoR*uR*(SR-uR)
	movapd	%xmm21, %xmm44	# rhoL*uL
	mulsd	%xmm42, %xmm44	# rhoL*uL*(SL-uL)
	subsd	%xmm44, %xmm43
	movapd	%xmm4, %xmm45
	subsd	%xmm11, %xmm45	# pL - pR
	addsd	%xmm45, %xmm43	# numerator

	movapd	%xmm7, %xmm45
	mulsd	%xmm41, %xmm45	# rhoR*(SR-uR)
	movapd	%xmm0, %xmm46
	mulsd	%xmm42, %xmm46	# rhoL*(SL-uL)
	subsd	%xmm46, %xmm45	# denominator

	divsd	%xmm45, %xmm43	# qs in xmm43

	movsd	$0.0, %xmm44
	ucomisd	%xmm44, %xmm43
	jbe	.Lhllc_left_star
	# qs >= 0: use left side, S = SL
	movapd	%xmm16, %xmm45	# S = SL
	movapd	%xmm1, %xmm46	# u = uL
	movapd	%xmm0, %xmm47	# rho = rhoL
	movapd	%xmm2, %xmm48	# v = vL
	movapd	%xmm3, %xmm49	# w = wL
	movapd	%xmm18, %xmm50	# E = EL
	movapd	%xmm4, %xmm51	# p = pL
	jmp	.Lhllc_star

	ucomisd	%xmm44, %xmm17
	jb	.Lhllc_right_star
	# qs < 0 and SR >= 0: use right side, S = SR
	movapd	%xmm17, %xmm45	# S = SR
	movapd	%xmm8, %xmm46	# u = uR
	movapd	%xmm7, %xmm47	# rho = rhoR
	movapd	%xmm9, %xmm48	# v = vR
	movapd	%xmm10, %xmm49	# w = wR
	movapd	%xmm19, %xmm50	# E = ER
	movapd	%xmm11, %xmm51	# p = pR
	jmp	.Lhllc_star

	# SR < 0: use F_R
.Lhllc_right:
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	%xmm35, (%rax)
	movsd	%xmm36, 8(%rax)
	movsd	%xmm37, 16(%rax)
	movsd	%xmm38, 24(%rax)
	movsd	%xmm39, 32(%rax)
	jmp	.Lnext_face

.Lhllc_left_star:
	# qs >= 0: S = SL, left side
	movapd	%xmm16, %xmm45
	movapd	%xmm1, %xmm46
	movapd	%xmm0, %xmm47
	movapd	%xmm2, %xmm48
	movapd	%xmm3, %xmm49
	movapd	%xmm18, %xmm50
	movapd	%xmm4, %xmm51
	jmp	.Lhllc_star

.Lhllc_right_star:
	# qs < 0 and SR >= 0: S = SR, right side
	movapd	%xmm17, %xmm45
	movapd	%xmm8, %xmm46
	movapd	%xmm7, %xmm47
	movapd	%xmm9, %xmm48
	movapd	%xmm10, %xmm49
	movapd	%xmm19, %xmm50
	movapd	%xmm11, %xmm51
	jmp	.Lhllc_star

.Lhllc_star:
	# xmm45 = S, xmm46 = u, xmm47 = rho, xmm48 = v, xmm49 = w, xmm50 = E, xmm51 = p, xmm43 = qs
	# ps = rho*(SL-u)*(qs-u) + p  [for left] or rho*(SR-u)*(qs-u) + p [for right]
	# But S is either SL or SR. The formula in the problem:
	# "contact pressure ps = rhoL (SL - uL)(qs - uL) + pL" for left side
	# For the right side it would be rhoR (SR - uR)(qs - uR) + pR
	# So ps = rho*(S-u)*(qs-u) + p

	movapd	%xmm45, %xmm52	# S
	subsd	%xmm46, %xmm52	# S - u
	movapd	%xmm43, %xmm53	# qs
	subsd	%xmm46, %xmm53	# qs - u
	movapd	%xmm47, %xmm54	# rho
	mulsd	%xmm52, %xmm54	# rho*(S-u)
	mulsd	%xmm53, %xmm54	# rho*(S-u)*(qs-u)
	addsd	%xmm51, %xmm54	# ps in xmm54

	# r = (S - u) / (S - qs)
	movapd	%xmm45, %xmm55
	subsd	%xmm43, %xmm55	# S - qs
	movapd	%xmm45, %xmm56
	subsd	%xmm46, %xmm56	# S - u
	divsd	%xmm55, %xmm56	# r in xmm56

	# Star state:
	# Qs[0] = rho * r
	movapd	%xmm47, %xmm57
	mulsd	%xmm56, %xmm57	# Qs[0]

	# Qs[1] = rho * r * qs
	movapd	%xmm57, %xmm58
	mulsd	%xmm43, %xmm58	# Qs[1]

	# Qs[2] = rho * v * r
	movapd	%xmm47, %xmm59
	mulsd	%xmm48, %xmm59
	mulsd	%xmm56, %xmm59	# Qs[2]

	# Qs[3] = rho * w * r
	movapd	%xmm47, %xmm60
	mulsd	%xmm49, %xmm60
	mulsd	%xmm56, %xmm60	# Qs[3]

	# Qs[4] = E * r + (ps * qs - p * u) / (S - qs)
	movapd	%xmm50, %xmm61
	mulsd	%xmm56, %xmm61	# E * r
	movapd	%xmm54, %xmm62
	mulsd	%xmm43, %xmm62	# ps * qs
	movapd	%xmm51, %xmm63
	mulsd	%xmm46, %xmm63	# p * u
	subsd	%xmm63, %xmm62	# ps*qs - p*u
	divsd	%xmm55, %xmm62	# / (S - qs)
	addsd	%xmm62, %xmm61	# Qs[4]

	# Physical flux on the chosen side:
	# F[0] = rho*u
	movapd	%xmm47, %xmm63
	mulsd	%xmm46, %xmm63	# rho*u

	# F[1] = rho*u^2 + p
	movapd	%xmm63, %xmm64
	mulsd	%xmm46, %xmm64
	addsd	%xmm51, %xmm64

	# F[2] = rho*u*v
	movapd	%xmm63, %xmm65
	mulsd	%xmm48, %xmm65

	# F[3] = rho*u*w
	movapd	%xmm63, %xmm66
	mulsd	%xmm49, %xmm66

	# F[4] = (E+p)*u
	movapd	%xmm50, %xmm67
	addsd	%xmm51, %xmm67
	mulsd	%xmm46, %xmm67

	# flux = F + S * (Qs - Q)
	# Q[0]=rho, Q[1]=rho*u, Q[2]=rho*v, Q[3]=rho*w, Q[4]=E

	# flux[0] = F[0] + S*(Qs[0] - Q[0])
	movapd	%xmm57, %xmm68
	subsd	%xmm47, %xmm68
	mulsd	%xmm45, %xmm68
	addsd	%xmm63, %xmm68

	# flux[1] = F[1] + S*(Qs[1] - Q[1])
	movapd	%xmm58, %xmm69
	subsd	%xmm63, %xmm69
	mulsd	%xmm45, %xmm69
	addsd	%xmm64, %xmm69

	# flux[2] = F[2] + S*(Qs[2] - Q[2])
	movapd	%xmm47, %xmm70
	mulsd	%xmm48, %xmm70	# rho*v = Q[2]
	movapd	%xmm59, %xmm71
	subsd	%xmm70, %xmm71
	mulsd	%xmm45, %xmm71
	addsd	%xmm65, %xmm71

	# flux[3] = F[3] + S*(Qs[3] - Q[3])
	movapd	%xmm47, %xmm72
	mulsd	%xmm49, %xmm72	# rho*w = Q[3]
	movapd	%xmm60, %xmm73
	subsd	%xmm72, %xmm73
	mulsd	%xmm45, %xmm73
	addsd	%xmm66, %xmm73

	# flux[4] = F[4] + S*(Qs[4] - Q[4])
	movapd	%xmm61, %xmm74
	subsd	%xmm50, %xmm74
	mulsd	%xmm45, %xmm74
	addsd	%xmm67, %xmm74

	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	%xmm68, (%rax)
	movsd	%xmm69, 8(%rax)
	movsd	%xmm71, 16(%rax)
	movsd	%xmm73, 24(%rax)
	movsd	%xmm74, 32(%rax)
	jmp	.Lnext_face

.Lzero_flux:
	movsd	$0.0, %xmm0
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%rbx, %rax
	movsd	%xmm0, (%rax)
	movsd	%xmm0, 8(%rax)
	movsd	%xmm0, 16(%rax)
	movsd	%xmm0, 24(%rax)
	movsd	%xmm0, 32(%rax)

.Lnext_face:
	incl	%rcx
	jmp	.Lloop_start

.Lloop_end:
	popl	%r10
	popl	%r11
	popl	%r12
	popl	%r13
	popl	%r14
	popl	%r15
	popl	%rbx
	popq	%rbp
	ret

.size	spark_riemann, .-spark_riemann
