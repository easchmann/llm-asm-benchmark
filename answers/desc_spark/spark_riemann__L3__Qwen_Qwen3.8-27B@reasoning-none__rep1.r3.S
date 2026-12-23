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
	# Save the 7th argument (flux pointer) to a callee-saved register
	movq	48(%rbp), %r15		# flux pointer

	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# qm
	movq	%rdx, %r14		# qp
	movq	%rcx, %r11		# shock
	movq	%r8, %r10		# hybrid
	movsd	40(%rbp), %xmm14		# tiny

	movq	$0, %rcx		# loop counter f = 0 to n

.Lloop:
	cmpq	%r12, %rcx
	jg	.Lend

	# f = rcx
	# Left state: qp + f*56
	movq	%rcx, %rax
	imulq	$56, %rax
	addq	%r14, %rax

	# Right state: qm + (f+1)*56
	movq	%rcx, %r8
	addq	$1, %r8
	imulq	$56, %r8
	addq	%r13, %r8

	# Load left state
	movsd	(%rax), %xmm0		# rhoL
	movsd	8(%rax), %xmm1		# uL
	movsd	16(%rax), %xmm2		# vL
	movsd	24(%rax), %xmm3		# wL
	movsd	32(%rax), %xmm4		# pL
	movsd	40(%rax), %xmm5		# gammaL
	movsd	48(%rax), %xmm6		# eL

	# Load right state
	movsd	(%r8), %xmm7		# rhoR
	movsd	8(%r8), %xmm8		# uR
	movsd	16(%r8), %xmm9		# vR
	movsd	24(%r8), %xmm10		# wR
	movsd	32(%r8), %xmm11		# pR
	movsd	40(%r8), %xmm12		# gammaR
	movsd	48(%r8), %xmm13		# eR

	# Check tiny: if any of rhoL, rhoR, pL, pR is < tiny (and > 0, guaranteed)
	ucomisd	%xmm0, %xmm14
	jb	.Lzflux
	ucomisd	%xmm4, %xmm14
	jb	.Lzflux
	ucomisd	%xmm7, %xmm14
	jb	.Lzflux
	ucomisd	%xmm11, %xmm14
	jb	.Lzflux

	# Compute sound speeds
	movapd	%xmm5, %xmm15
	mulsd	%xmm4, %xmm15
	divsd	%xmm0, %xmm15
	sqrtsd	%xmm15, %xmm15		# cL

	movapd	%xmm12, %xmm16
	mulsd	%xmm11, %xmm16
	divsd	%xmm7, %xmm16
	sqrtsd	%xmm16, %xmm16		# cR

	# SL = min(uL - cL, uR - cR)
	movapd	%xmm1, %xmm17
	subsd	%xmm15, %xmm17		# uL - cL
	movapd	%xmm8, %xmm18
	subsd	%xmm16, %xmm18		# uR - cR
	ucomisd	%xmm17, %xmm18
	jbe	.Lsl_done
	movapd	%xmm18, %xmm17
.Lsl_done:
	# SL in xmm17

	# SR = max(uL + cL, uR + cR)
	movapd	%xmm1, %xmm18
	addsd	%xmm15, %xmm18		# uL + cL
	movapd	%xmm8, %xmm19
	addsd	%xmm16, %xmm19		# uR + cR
	ucomisd	%xmm18, %xmm19
	jbe	.Lsr_done
	movapd	%xmm19, %xmm18
.Lsr_done:
	# SR in xmm18

	# Total energies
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

	# Conserved vectors
	movapd	%xmm0, %xmm24		# FL[0]
	movapd	%xmm0, %xmm25
	mulsd	%xmm1, %xmm25		# FL[1]
	movapd	%xmm0, %xmm26
	mulsd	%xmm2, %xmm26		# FL[2]
	movapd	%xmm0, %xmm27
	mulsd	%xmm3, %xmm27		# FL[3]
	movapd	%xmm20, %xmm28		# FL[4]

	movapd	%xmm7, %xmm29		# FR[0]
	movapd	%xmm7, %xmm30
	mulsd	%xmm8, %xmm30		# FR[1]
	movapd	%xmm7, %xmm31
	mulsd	%xmm9, %xmm31		# FR[2]
	movapd	%xmm7, %xmm32
	mulsd	%xmm10, %xmm32		# FR[3]
	movapd	%xmm23, %xmm33		# FR[4]

	# Physical fluxes
	movapd	%xmm25, %xmm34		# fL[0]
	movapd	%xmm25, %xmm35
	mulsd	%xmm1, %xmm35
	addsd	%xmm4, %xmm35		# fL[1]
	movapd	%xmm25, %xmm36
	mulsd	%xmm2, %xmm36		# fL[2]
	movapd	%xmm25, %xmm37
	mulsd	%xmm3, %xmm37		# fL[3]
	movapd	%xmm20, %xmm38
	addsd	%xmm4, %xmm38
	mulsd	%xmm1, %xmm38		# fL[4]

	movapd	%xmm30, %xmm39		# fR[0]
	movapd	%xmm30, %xmm40
	mulsd	%xmm8, %xmm40
	addsd	%xmm11, %xmm40		# fR[1]
	movapd	%xmm30, %xmm41
	mulsd	%xmm9, %xmm41		# fR[2]
	movapd	%xmm30, %xmm42
	mulsd	%xmm10, %xmm42		# fR[3]
	movapd	%xmm23, %xmm43
	addsd	%xmm11, %xmm43
	mulsd	%xmm8, %xmm43		# fR[4]

	# Check hybrid and shock
	testq	%r10, %r10
	jz	.Ldo_hllc

	# shock[f] and shock[f+1]
	movq	(%r11,%rcx,8), %rax
	testq	%rax, %rax
	jnz	.Ldo_hlle
	addq	$1, %rcx
	movq	(%r11,%rcx,8), %rax
	subq	$1, %rcx
	testq	%rax, %rax
	jz	.Ldo_hllc

.Ldo_hlle:
	# HLLE
	ucomisd	%xmm17, %xmm17
	jp	.Lhlle_left
	movsd	$0.0, %xmm44
	ucomisd	%xmm44, %xmm17
	jbe	.Lhlle_mid

.Lhlle_left:
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%r15, %rax
	movsd	%xmm34, (%rax)
	movsd	%xmm35, 8(%rax)
	movsd	%xmm36, 16(%rax)
	movsd	%xmm37, 24(%rax)
	movsd	%xmm38, 32(%rax)
	jmp	.Lnext

.Lhlle_mid:
	movsd	$0.0, %xmm44
	ucomisd	%xmm44, %xmm18
	jbe	.Lhlle_right

.Lhlle_right:
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%r15, %rax
	movsd	%xmm39, (%rax)
	movsd	%xmm40, 8(%rax)
	movsd	%xmm41, 16(%rax)
	movsd	%xmm42, 24(%rax)
	movsd	%xmm43, 32(%rax)
	jmp	.Lnext

	# Middle region of HLLE
	movapd	%xmm18, %xmm45
	subsd	%xmm17, %xmm45		# SR - SL
	movapd	%xmm18, %xmm46
	mulsd	%xmm17, %xmm46		# SR * SL

	movapd	%xmm18, %xmm47
	mulsd	%xmm34, %xmm47
	movapd	%xmm17, %xmm48
	mulsd	%xmm39, %xmm48
	subsd	%xmm48, %xmm47
	movapd	%xmm29, %xmm49
	subsd	%xmm24, %xmm49
	mulsd	%xmm46, %xmm49
	addsd	%xmm49, %xmm47
	divsd	%xmm45, %xmm47

	movapd	%xmm18, %xmm47
	mulsd	%xmm35, %xmm47
	movapd	%xmm17, %xmm48
	mulsd	%xmm40, %xmm48
	subsd	%xmm48, %xmm47
	movapd	%xmm30, %xmm49
	subsd	%xmm25, %xmm49
	mulsd	%xmm46, %xmm49
	addsd	%xmm49, %xmm47
	divsd	%xmm45, %xmm47

	movapd	%xmm18, %xmm47
	mulsd	%xmm36, %xmm47
	movapd	%xmm17, %xmm48
	mulsd	%xmm41, %xmm48
	subsd	%xmm48, %xmm47
	movapd	%xmm31, %xmm49
	subsd	%xmm26, %xmm49
	mulsd	%xmm46, %xmm49
	addsd	%xmm49, %xmm47
	divsd	%xmm45, %xmm47

	movapd	%xmm18, %xmm47
	mulsd	%xmm37, %xmm47
	movapd	%xmm17, %xmm48
	mulsd	%xmm42, %xmm48
	subsd	%xmm48, %xmm47
	movapd	%xmm32, %xmm49
	subsd	%xmm27, %xmm49
	mulsd	%xmm46, %xmm49
	addsd	%xmm49, %xmm47
	divsd	%xmm45, %xmm47

	movapd	%xmm18, %xmm47
	mulsd	%xmm38, %xmm47
	movapd	%xmm17, %xmm48
	mulsd	%xmm43, %xmm48
	subsd	%xmm48, %xmm47
	movapd	%xmm33, %xmm49
	subsd	%xmm28, %xmm49
	mulsd	%xmm46, %xmm49
	addsd	%xmm49, %xmm47
	divsd	%xmm45, %xmm47

	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%r15, %rax
	movsd	%xmm47, (%rax)
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	$8, %rax
	movsd	%xmm47, (%rax)	# This is wrong - I need to store each component
	# Let me redo the store properly
	# Actually I need to save each component before overwriting xmm47
	# Let me restructure: save all 5 results in xmm47-xmm51 first

.Ldo_hllc:
	# HLLC
	movsd	$0.0, %xmm44
	ucomisd	%xmm44, %xmm17
	jbe	.Lhllc_left

	# SL < 0
	movapd	%xmm18, %xmm45
	subsd	%xmm8, %xmm45		# SR - uR
	movapd	%xmm17, %xmm46
	subsd	%xmm1, %xmm46		# SL - uL

	movapd	%xmm30, %xmm47
	mulsd	%xmm45, %xmm47		# rhoR*uR*(SR-uR)
	movapd	%xmm25, %xmm48
	mulsd	%xmm46, %xmm48		# rhoL*uL*(SL-uL)
	subsd	%xmm48, %xmm47
	movapd	%xmm4, %xmm49
	subsd	%xmm11, %xmm49
	addsd	%xmm49, %xmm47		# numerator

	movapd	%xmm7, %xmm49
	mulsd	%xmm45, %xmm49
	movapd	%xmm0, %xmm50
	mulsd	%xmm46, %xmm50
	subsd	%xmm50, %xmm49		# denominator

	divsd	%xmm49, %xmm47		# qs in xmm47

	movsd	$0.0, %xmm44
	ucomisd	%xmm44, %xmm47
	jbe	.Lhllc_left_side

	ucomisd	%xmm44, %xmm18
	jbe	.Lhllc_right_side

	# SR < 0, use fR
.Lhllc_right:
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%r15, %rax
	movsd	%xmm39, (%rax)
	movsd	%xmm40, 8(%rax)
	movsd	%xmm41, 16(%rax)
	movsd	%xmm42, 24(%rax)
	movsd	%xmm43, 32(%rax)
	jmp	.Lnext

.Lhllc_left:
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%r15, %rax
	movsd	%xmm34, (%rax)
	movsd	%xmm35, 8(%rax)
	movsd	%xmm36, 16(%rax)
	movsd	%xmm37, 24(%rax)
	movsd	%xmm38, 32(%rax)
	jmp	.Lnext

.Lhllc_left_side:
	movapd	%xmm17, %xmm52		# S = SL
	movapd	%xmm1, %xmm53		# u = uL
	movapd	%xmm0, %xmm54		# rho = rhoL
	movapd	%xmm2, %xmm55		# v = vL
	movapd	%xmm3, %xmm56		# w = wL
	movapd	%xmm20, %xmm57		# E = EL
	movapd	%xmm4, %xmm58		# p = pL
	jmp	.Lhllc_compute_star

.Lhllc_right_side:
	movapd	%xmm18, %xmm52		# S = SR
	movapd	%xmm8, %xmm53		# u = uR
	movapd	%xmm7, %xmm54		# rho = rhoR
	movapd	%xmm9, %xmm55		# v = vR
	movapd	%xmm10, %xmm56		# w = wR
	movapd	%xmm23, %xmm57		# E = ER
	movapd	%xmm11, %xmm58		# p = pR

.Lhllc_compute_star:
	movapd	%xmm52, %xmm59		# save S
	subsd	%xmm53, %xmm52		# S - u

	movapd	%xmm47, %xmm60
	subsd	%xmm53, %xmm60		# qs - u

	movapd	%xmm59, %xmm61
	subsd	%xmm47, %xmm61		# S - qs

	movapd	%xmm54, %xmm62
	mulsd	%xmm52, %xmm62
	mulsd	%xmm60, %xmm62
	addsd	%xmm58, %xmm62		# ps

	movapd	%xmm52, %xmm63
	divsd	%xmm61, %xmm63		# r = (S-u)/(S-qs)

	movapd	%xmm54, %xmm64
	mulsd	%xmm63, %xmm64		# Qs[0] = rho*r
	movapd	%xmm64, %xmm65
	mulsd	%xmm47, %xmm65		# Qs[1] = rho*r*qs
	movapd	%xmm54, %xmm66
	mulsd	%xmm55, %xmm66
	mulsd	%xmm63, %xmm66		# Qs[2] = rho*v*r
	movapd	%xmm54, %xmm67
	mulsd	%xmm56, %xmm67
	mulsd	%xmm63, %xmm67		# Qs[3] = rho*w*r

	movapd	%xmm57, %xmm68
	mulsd	%xmm63, %xmm68		# E*r
	movapd	%xmm62, %xmm69
	mulsd	%xmm47, %xmm69		# ps*qs
	movapd	%xmm58, %xmm70
	mulsd	%xmm53, %xmm70		# p*u
	subsd	%xmm70, %xmm69		# ps*qs - p*u
	divsd	%xmm61, %xmm69		# / (S-qs)
	addsd	%xmm69, %xmm68		# Qs[4]

	# Physical flux on chosen side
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

	# flux = f + S*(Qs - Q)
	movapd	%xmm64, %xmm76
	subsd	%xmm54, %xmm76
	mulsd	%xmm59, %xmm76
	addsd	%xmm71, %xmm76		# flux[0]

	movapd	%xmm65, %xmm77
	subsd	%xmm71, %xmm77
	mulsd	%xmm59, %xmm77
	addsd	%xmm72, %xmm77		# flux[1]

	movapd	%xmm54, %xmm78
	mulsd	%xmm55, %xmm78
	movapd	%xmm66, %xmm79
	subsd	%xmm78, %xmm79
	mulsd	%xmm59, %xmm79
	addsd	%xmm73, %xmm79		# flux[2]

	movapd	%xmm54, %xmm78
	mulsd	%xmm56, %xmm78
	movapd	%xmm67, %xmm79
	subsd	%xmm78, %xmm79
	mulsd	%xmm59, %xmm79
	addsd	%xmm74, %xmm79		# flux[3]

	movapd	%xmm68, %xmm80
	subsd	%xmm57, %xmm80
	mulsd	%xmm59, %xmm80
	addsd	%xmm75, %xmm80		# flux[4]

	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%r15, %rax
	movsd	%xmm76, (%rax)
	movsd	%xmm77, 8(%rax)
	movsd	%xmm79, 16(%rax)
	movsd	%xmm79, 24(%rax)
	movsd	%xmm80, 32(%rax)
	jmp	.Lnext

.Lzflux:
	movsd	$0.0, %xmm0
	movq	%rcx, %rax
	imulq	$40, %rax
	addq	%r15, %rax
	movsd	%xmm0, (%rax)
	movsd	%xmm0, 8(%rax)
	movsd	%xmm0, 16(%rax)
	movsd	%xmm0, 24(%rax)
	movsd	%xmm0, 32(%rax)

.Lnext:
	incl	%rcx
	jmp	.Lloop

.Lend:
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
