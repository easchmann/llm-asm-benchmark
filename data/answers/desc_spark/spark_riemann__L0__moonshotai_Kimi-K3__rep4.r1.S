	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
#   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
#   xmm0 = tiny, r9 = flux
#
# Stack frame (from %rsp):
#    0.. 39 : UL[5]
#   40.. 79 : UR[5]
#   80..119 : FL[5]
#  120..159 : FR[5]
#  160..199 : US[5]
#  200..207 : ps
#
# Register use inside the loop:
#   r10 = R pointer (qm + 7*(f+1)), r11 = L pointer (qp + 7*f)
#   rcx = &shock[f], r9 = &flux[5*f], rax = remaining iteration count
#   xmm1=rL xmm2=uL xmm3=pL xmm4=rR xmm5=uR xmm6=pR
#   xmm9=SL xmm10=SR xmm11=qs
#   xmm13=0.5 xmm14=0.0 xmm15=tiny

spark_riemann:
	movsd	%xmm0, %xmm15		# tiny
	xorpd	%xmm14, %xmm14		# 0.0
	movsd	.LChalf(%rip), %xmm13	# 0.5
	leaq	56(%rsi), %r10		# R = qm + 7*(0+1)
	movq	%rdx, %r11		# L = qp
	movq	%rdi, %rax
	incq	%rax			# n+1 faces
	subq	$216, %rsp

.Lloop:
	# load primitive state
	movsd	0(%r11), %xmm1		# rL = L[DENS]
	movsd	8(%r11), %xmm2		# uL = L[VELX]
	movsd	32(%r11), %xmm3		# pL = L[PRES]
	movsd	0(%r10), %xmm4		# rR = R[DENS]
	movsd	8(%r10), %xmm5		# uR = R[VELX]
	movsd	32(%r10), %xmm6		# pR = R[PRES]

	# vacuum / tiny test
	ucomisd	%xmm15, %xmm1		# rL < tiny ?
	jae	1f
	ucomisd	%xmm14, %xmm1		# rL > 0 ?
	ja	.Lzero
1:	ucomisd	%xmm15, %xmm4		# rR < tiny ?
	jae	2f
	ucomisd	%xmm14, %xmm4		# rR > 0 ?
	ja	.Lzero
2:	ucomisd	%xmm15, %xmm3		# pL < tiny ?
	jae	3f
	ucomisd	%xmm14, %xmm3		# pL > 0 ?
	ja	.Lzero
3:	ucomisd	%xmm15, %xmm6		# pR < tiny ?
	jae	4f
	ucomisd	%xmm14, %xmm6		# pR > 0 ?
	ja	.Lzero
4:
	# sound speeds
	movsd	40(%r11), %xmm7		# L[GAMC]
	mulsd	%xmm3, %xmm7
	divsd	%xmm1, %xmm7
	sqrtsd	%xmm7, %xmm7		# cL
	movsd	40(%r10), %xmm8		# R[GAMC]
	mulsd	%xmm6, %xmm8
	divsd	%xmm4, %xmm8
	sqrtsd	%xmm8, %xmm8		# cR
	# SL = min(uL-cL, uR-cR)
	movsd	%xmm2, %xmm9
	subsd	%xmm7, %xmm9		# uL - cL
	movsd	%xmm5, %xmm11
	subsd	%xmm8, %xmm11		# uR - cR
	minsd	%xmm11, %xmm9		# SL
	# SR = max(uL+cL, uR+cR)
	movsd	%xmm2, %xmm10
	addsd	%xmm7, %xmm10		# uL + cL
	movsd	%xmm5, %xmm11
	addsd	%xmm8, %xmm11		# uR + cR
	maxsd	%xmm11, %xmm10		# SR

	# u2L = vx^2 + vy^2 + vz^2 (left)
	movsd	8(%r11), %xmm7
	mulsd	%xmm7, %xmm7
	movsd	16(%r11), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7
	movsd	24(%r11), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7		# u2L
	# UL
	movsd	%xmm1, 0(%rsp)		# UL[0] = rL
	movsd	%xmm1, %xmm8
	mulsd	%xmm2, %xmm8
	movsd	%xmm8, 8(%rsp)		# UL[1] = rL*uL
	movsd	16(%r11), %xmm8
	mulsd	%xmm1, %xmm8
	movsd	%xmm8, 16(%rsp)		# UL[2] = rL*vyL
	movsd	24(%r11), %xmm8
	mulsd	%xmm1, %xmm8
	movsd	%xmm8, 24(%rsp)		# UL[3] = rL*vzL
	movsd	%xmm13, %xmm8
	mulsd	%xmm1, %xmm8		# 0.5*rL
	mulsd	%xmm7, %xmm8		# 0.5*rL*u2L
	addsd	48(%r11), %xmm8		# + L[RHOE]
	movsd	%xmm8, 32(%rsp)		# UL[4]

	# u2R
	movsd	8(%r10), %xmm7
	mulsd	%xmm7, %xmm7
	movsd	16(%r10), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7
	movsd	24(%r10), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7		# u2R
	# UR
	movsd	%xmm4, 40(%rsp)		# UR[0] = rR
	movsd	%xmm4, %xmm8
	mulsd	%xmm5, %xmm8
	movsd	%xmm8, 48(%rsp)		# UR[1] = rR*uR
	movsd	16(%r10), %xmm8
	mulsd	%xmm4, %xmm8
	movsd	%xmm8, 56(%rsp)		# UR[2]
	movsd	24(%r10), %xmm8
	mulsd	%xmm4, %xmm8
	movsd	%xmm8, 64(%rsp)		# UR[3]
	movsd	%xmm13, %xmm8
	mulsd	%xmm4, %xmm8
	mulsd	%xmm7, %xmm8
	addsd	48(%r10), %xmm8		# + R[RHOE]
	movsd	%xmm8, 72(%rsp)		# UR[4]

	# FL
	movsd	%xmm1, %xmm8
	mulsd	%xmm2, %xmm8		# FL[0] = rL*uL
	movsd	%xmm8, 80(%rsp)
	movsd	%xmm8, %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm3, %xmm7
	movsd	%xmm7, 88(%rsp)		# FL[1] = FL[0]*uL + pL
	movsd	%xmm8, %xmm7
	mulsd	16(%r11), %xmm7
	movsd	%xmm7, 96(%rsp)		# FL[2] = FL[0]*vyL
	movsd	%xmm8, %xmm7
	mulsd	24(%r11), %xmm7
	movsd	%xmm7, 104(%rsp)	# FL[3] = FL[0]*vzL
	movsd	32(%rsp), %xmm7		# UL[4]
	addsd	%xmm3, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, 112(%rsp)	# FL[4] = (UL[4]+pL)*uL

	# FR
	movsd	%xmm4, %xmm8
	mulsd	%xmm5, %xmm8		# FR[0] = rR*uR
	movsd	%xmm8, 120(%rsp)
	movsd	%xmm8, %xmm7
	mulsd	%xmm5, %xmm7
	addsd	%xmm6, %xmm7
	movsd	%xmm7, 128(%rsp)	# FR[1] = FR[0]*uR + pR
	movsd	%xmm8, %xmm7
	mulsd	16(%r10), %xmm7
	movsd	%xmm7, 136(%rsp)	# FR[2]
	movsd	%xmm8, %xmm7
	mulsd	24(%r10), %xmm7
	movsd	%xmm7, 144(%rsp)	# FR[3]
	movsd	72(%rsp), %xmm7		# UR[4]
	addsd	%xmm6, %xmm7
	mulsd	%xmm5, %xmm7
	movsd	%xmm7, 152(%rsp)	# FR[4] = (UR[4]+pR)*uR

	# hybrid path?
	testq	%r8, %r8
	je	.Lnohyb
	movq	0(%rcx), %rdx		# shock[f]
	orq	8(%rcx), %rdx		# shock[f] | shock[f+1]
	je	.Lnohyb

	# HLL branch
	ucomisd	%xmm14, %xmm9
	ja	.LcopyFL		# SL > 0
	ucomisd	%xmm14, %xmm10
	jb	.LcopyFR		# SR < 0
	# F = (SR*FL - SL*FR + SR*SL*(UR-UL)) / (SR-SL)
	movsd	%xmm10, %xmm7
	subsd	%xmm9, %xmm7		# SR-SL
	movsd	%xmm10, %xmm8
	mulsd	%xmm9, %xmm8		# SR*SL
	xorl	%esi, %esi
.Lhllv:
	movsd	80(%rsp,%rsi,8), %xmm0
	mulsd	%xmm10, %xmm0		# SR*FL[v]
	movsd	120(%rsp,%rsi,8), %xmm11
	mulsd	%xmm9, %xmm11		# SL*FR[v]
	subsd	%xmm11, %xmm0
	movsd	40(%rsp,%rsi,8), %xmm11
	subsd	0(%rsp,%rsi,8), %xmm11	# UR[v]-UL[v]
	mulsd	%xmm8, %xmm11		# SR*SL*(UR-UL)
	addsd	%xmm11, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 0(%r9,%rsi,8)
	incq	%rsi
	cmpq	$5, %rsi
	jb	.Lhllv
	jmp	.Lnext

	# non-hybrid: HLLC
.Lnohyb:
	ucomisd	%xmm14, %xmm9
	jae	.LcopyFL		# SL >= 0
	# qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
	#      / (rR*(SR-uR) - rL*(SL-uL))
	movsd	%xmm10, %xmm7
	subsd	%xmm5, %xmm7		# nR = SR-uR
	movsd	%xmm9, %xmm8
	subsd	%xmm2, %xmm8		# nL = SL-uL
	movsd	%xmm4, %xmm0
	mulsd	%xmm5, %xmm0
	mulsd	%xmm7, %xmm0		# rR*uR*(SR-uR)
	movsd	%xmm1, %xmm11
	mulsd	%xmm2, %xmm11
	mulsd	%xmm8, %xmm11		# rL*uL*(SL-uL)
	subsd	%xmm11, %xmm0
	addsd	%xmm3, %xmm0
	subsd	%xmm6, %xmm0		# numerator
	movsd	%xmm4, %xmm11
	mulsd	%xmm7, %xmm11		# rR*(SR-uR)
	movsd	%xmm1, %xmm12
	mulsd	%xmm8, %xmm12		# rL*(SL-uL)
	subsd	%xmm12, %xmm11		# denominator
	divsd	%xmm11, %xmm0
	movsd	%xmm0, %xmm11		# qs
	# ps = rL*nL*(qs-uL) + pL
	movsd	%xmm11, %xmm12
	subsd	%xmm2, %xmm12		# qs-uL
	movsd	%xmm1, %xmm0
	mulsd	%xmm8, %xmm0		# rL*nL
	mulsd	%xmm12, %xmm0		# *(qs-uL)
	addsd	%xmm3, %xmm0		# +pL
	movsd	%xmm0, 200(%rsp)	# ps
	# dL = SL - qs
	movsd	%xmm9, %xmm12
	subsd	%xmm11, %xmm12
	# branch on qs, SR
	ucomisd	%xmm14, %xmm11
	jae	.LstarL			# qs >= 0
	ucomisd	%xmm14, %xmm10
	jae	.LstarR			# SR >= 0
	jmp	.LcopyFR		# else F = FR

.LstarL:
	movq	%rsp, %rsi		# U  = UL
	leaq	80(%rsp), %rdx		# FF = FL
	movsd	0(%rsp), %xmm0		# UL[0]
	mulsd	%xmm8, %xmm0		# *nL
	divsd	%xmm12, %xmm0		# /dL
	movsd	%xmm0, 160(%rsp)	# US[0]
	mulsd	%xmm11, %xmm0		# *qs
	movsd	%xmm0, 168(%rsp)	# US[1]
	movsd	16(%rsp), %xmm0		# UL[2]
	mulsd	%xmm8, %xmm0
	divsd	%xmm12, %xmm0
	movsd	%xmm0, 176(%rsp)	# US[2]
	movsd	24(%rsp), %xmm0		# UL[3]
	mulsd	%xmm8, %xmm0
	divsd	%xmm12, %xmm0
	movsd	%xmm0, 184(%rsp)	# US[3]
	movsd	32(%rsp), %xmm0		# UL[4]
	mulsd	%xmm8, %xmm0
	divsd	%xmm12, %xmm0		# UL[4]*nL/dL
	movsd	200(%rsp), %xmm7	# ps
	mulsd	%xmm11, %xmm7		# ps*qs
	movsd	%xmm3, %xmm8		# pL
	mulsd	%xmm2, %xmm8		# pL*uL
	subsd	%xmm8, %xmm7		# ps*qs - pL*uL
	divsd	%xmm12, %xmm7		# /dL
	addsd	%xmm7, %xmm0
	movsd	%xmm0, 192(%rsp)	# US[4]
	movsd	%xmm9, %xmm12		# S = SL
	jmp	.Lfinish

.LstarR:
	leaq	40(%rsp), %rsi		# U  = UR
	leaq	120(%rsp), %rdx		# FF = FR
	movsd	%xmm10, %xmm12
	subsd	%xmm11, %xmm12		# dR = SR - qs
	movsd	40(%rsp), %xmm0		# UR[0]
	mulsd	%xmm7, %xmm0		# *nR
	divsd	%xmm12, %xmm0		# /dR
	movsd	%xmm0, 160(%rsp)	# US[0]
	mulsd	%xmm11, %xmm0		# *qs
	movsd	%xmm0, 168(%rsp)	# US[1]
	movsd	56(%rsp), %xmm0		# UR[2]
	mulsd	%xmm7, %xmm0
	divsd	%xmm12, %xmm0
	movsd	%xmm0, 176(%rsp)	# US[2]
	movsd	64(%rsp), %xmm0		# UR[3]
	mulsd	%xmm7, %xmm0
	divsd	%xmm12, %xmm0
	movsd	%xmm0, 184(%rsp)	# US[3]
	movsd	72(%rsp), %xmm0		# UR[4]
	mulsd	%xmm7, %xmm0
	divsd	%xmm12, %xmm0		# UR[4]*nR/dR
	movsd	200(%rsp), %xmm8	# ps
	mulsd	%xmm11, %xmm8		# ps*qs
	movsd	%xmm6, %xmm7		# pR
	mulsd	%xmm5, %xmm7		# pR*uR
	subsd	%xmm7, %xmm8		# ps*qs - pR*uR
	divsd	%xmm12, %xmm8		# /dR
	addsd	%xmm8, %xmm0
	movsd	%xmm0, 192(%rsp)	# US[4]
	movsd	%xmm10, %xmm12		# S = SR
	jmp	.Lfinish

	# F[v] = FF[v] + S*(US[v] - U[v])   (xmm12 = S, rdx = FF, rsi = U)
.Lfinish:
	movsd	0(%rdx), %xmm0
	movsd	160(%rsp), %xmm7
	subsd	0(%rsi), %xmm7
	mulsd	%xmm12, %xmm7
	addsd	%xmm7, %xmm0
	movsd	%xmm0, 0(%r9)
	movsd	8(%rdx), %xmm0
	movsd	168(%rsp), %xmm7
	subsd	8(%rsi), %xmm7
	mulsd	%xmm12, %xmm7
	addsd	%xmm7, %xmm0
	movsd	%xmm0, 8(%r9)
	movsd	16(%rdx), %xmm0
	movsd	176(%rsp), %xmm7
	subsd	16(%rsi), %xmm7
	mulsd	%xmm12, %xmm7
	addsd	%xmm7, %xmm0
	movsd	%xmm0, 16(%r9)
	movsd	24(%rdx), %xmm0
	movsd	184(%rsp), %xmm7
	subsd	24(%rsi), %xmm7
	mulsd	%xmm12, %xmm7
	addsd	%xmm7, %xmm0
	movsd	%xmm0, 24(%r9)
	movsd	32(%rdx), %xmm0
	movsd	192(%rsp), %xmm7
	subsd	32(%rsi), %xmm7
	mulsd	%xmm12, %xmm7
	addsd	%xmm7, %xmm0
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext

	# F = FL
.LcopyFL:
	movsd	80(%rsp), %xmm0
	movsd	%xmm0, 0(%r9)
	movsd	88(%rsp), %xmm0
	movsd	%xmm0, 8(%r9)
	movsd	96(%rsp), %xmm0
	movsd	%xmm0, 16(%r9)
	movsd	104(%rsp), %xmm0
	movsd	%xmm0, 24(%r9)
	movsd	112(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext

	# F = FR
.LcopyFR:
	movsd	120(%rsp), %xmm0
	movsd	%xmm0, 0(%r9)
	movsd	128(%rsp), %xmm0
	movsd	%xmm0, 8(%r9)
	movsd	136(%rsp), %xmm0
	movsd	%xmm0, 16(%r9)
	movsd	144(%rsp), %xmm0
	movsd	%xmm0, 24(%r9)
	movsd	152(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext

	# F = 0
.Lzero:
	movsd	%xmm14, 0(%r9)
	movsd	%xmm14, 8(%r9)
	movsd	%xmm14, 16(%r9)
	movsd	%xmm14, 24(%r9)
	movsd	%xmm14, 32(%r9)

.Lnext:
	addq	$56, %r10		# R += 7 doubles
	addq	$56, %r11		# L += 7 doubles
	addq	$8,  %rcx		# shock++
	addq	$40, %r9		# flux += 5 doubles
	decq	%rax
	jne	.Lloop

	addq	$216, %rsp
	ret
	.size	spark_riemann, .-spark_riemann

	.section	.rodata
	.align 8
.LChalf:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
