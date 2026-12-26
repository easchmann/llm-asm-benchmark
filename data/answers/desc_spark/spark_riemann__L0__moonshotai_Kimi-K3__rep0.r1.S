	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

/* void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny, double *flux)
 * rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid, xmm0 = tiny, r9 = flux
 *
 * Stack frame layout (200 bytes):
 *   0(%rsp)   UL[0..4]
 *   40(%rsp)  UR[0..4]
 *   80(%rsp)  FL[0..4]
 *   120(%rsp) FR[0..4]
 *
 * Register use inside the loop:
 *   rbx  = remaining iteration count (n+1)
 *   r10  = L = qp + 7*f
 *   r11  = R = qm + 7*(f+1)
 *   r12  = &shock[f]
 *   r13  = hybrid
 *   r14  = F = flux + 5*f
 *   xmm13 = 0.5, xmm14 = 0.0, xmm15 = tiny
 */

spark_riemann:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	subq	$200, %rsp

	leaq	1(%rdi), %rbx		# n+1 faces
	movq	%rdx, %r10		# L = qp
	leaq	56(%rsi), %r11		# R = qm + 7
	movq	%rcx, %r12		# shock
	movq	%r8, %r13		# hybrid
	movq	%r9, %r14		# flux

	movapd	%xmm0, %xmm15		# tiny
	xorpd	%xmm14, %xmm14		# 0.0
	movsd	.LChalf(%rip), %xmm13	# 0.5

.Lloop:
	movsd	0(%r10), %xmm1		# rL = L[DENS]
	movsd	8(%r10), %xmm2		# uL = L[VELX]
	movsd	32(%r10), %xmm3		# pL = L[PRES]
	movsd	0(%r11), %xmm4		# rR = R[DENS]
	movsd	8(%r11), %xmm5		# uR = R[VELX]
	movsd	32(%r11), %xmm6		# pR = R[PRES]

	/* vacuum guard: zero flux when (0 < x < tiny) for rL, rR, pL, pR */
	ucomisd	%xmm14, %xmm1
	jbe	1f
	ucomisd	%xmm15, %xmm1
	jb	.Lzero
1:
	ucomisd	%xmm14, %xmm4
	jbe	2f
	ucomisd	%xmm15, %xmm4
	jb	.Lzero
2:
	ucomisd	%xmm14, %xmm3
	jbe	3f
	ucomisd	%xmm15, %xmm3
	jb	.Lzero
3:
	ucomisd	%xmm14, %xmm6
	jbe	4f
	ucomisd	%xmm15, %xmm6
	jb	.Lzero
4:
	# cL = sqrt(gamL*pL/rL), cR = sqrt(gamR*pR/rR)
	movsd	40(%r10), %xmm7
	mulsd	%xmm3, %xmm7
	divsd	%xmm1, %xmm7
	sqrtsd	%xmm7, %xmm7		# cL
	movsd	40(%r11), %xmm8
	mulsd	%xmm6, %xmm8
	divsd	%xmm4, %xmm8
	sqrtsd	%xmm8, %xmm8		# cR

	# SL = min(uL-cL, uR-cR)
	movapd	%xmm2, %xmm9
	subsd	%xmm7, %xmm9
	movapd	%xmm5, %xmm10
	subsd	%xmm8, %xmm10
	minsd	%xmm10, %xmm9		# xmm9 = SL
	# SR = max(uL+cL, uR+cR)
	movapd	%xmm2, %xmm11
	addsd	%xmm7, %xmm11
	movapd	%xmm5, %xmm12
	addsd	%xmm8, %xmm12
	maxsd	%xmm12, %xmm11		# xmm11 = SR

	# u2L = uL*uL + vL*vL + wL*wL
	movapd	%xmm2, %xmm0
	mulsd	%xmm2, %xmm0
	movsd	16(%r10), %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm0
	movsd	24(%r10), %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm0		# u2L

	# UL
	movsd	%xmm1, 0(%rsp)		# UL[0] = rL
	movapd	%xmm1, %xmm10
	mulsd	%xmm2, %xmm10		# UL[1] = rL*uL (also FL[0])
	movsd	%xmm10, 8(%rsp)
	movapd	%xmm1, %xmm12
	mulsd	16(%r10), %xmm12	# UL[2] = rL*L[VELY]
	movsd	%xmm12, 16(%rsp)
	movapd	%xmm1, %xmm12
	mulsd	24(%r10), %xmm12	# UL[3] = rL*L[VELZ]
	movsd	%xmm12, 24(%rsp)
	movapd	%xmm13, %xmm12
	mulsd	%xmm1, %xmm12
	mulsd	%xmm0, %xmm12
	addsd	48(%r10), %xmm12	# UL[4] = 0.5*rL*u2L + L[RHOE]
	movsd	%xmm12, 32(%rsp)

	# FL
	movsd	%xmm10, 80(%rsp)	# FL[0] = rL*uL
	movapd	%xmm10, %xmm0
	mulsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0		# FL[1] = FL[0]*uL + pL
	movsd	%xmm0, 88(%rsp)
	movapd	%xmm10, %xmm0
	mulsd	16(%r10), %xmm0		# FL[2] = FL[0]*L[VELY]
	movsd	%xmm0, 96(%rsp)
	movapd	%xmm10, %xmm0
	mulsd	24(%r10), %xmm0		# FL[3] = FL[0]*L[VELZ]
	movsd	%xmm0, 104(%rsp)
	movapd	%xmm12, %xmm0
	addsd	%xmm3, %xmm0
	mulsd	%xmm2, %xmm0		# FL[4] = (UL[4]+pL)*uL
	movsd	%xmm0, 112(%rsp)

	# u2R = uR*uR + vR*vR + wR*wR
	movapd	%xmm5, %xmm0
	mulsd	%xmm5, %xmm0
	movsd	16(%r11), %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm0
	movsd	24(%r11), %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm0		# u2R

	# UR
	movsd	%xmm4, 40(%rsp)		# UR[0] = rR
	movapd	%xmm4, %xmm10
	mulsd	%xmm5, %xmm10		# UR[1] = rR*uR (also FR[0])
	movsd	%xmm10, 48(%rsp)
	movapd	%xmm4, %xmm12
	mulsd	16(%r11), %xmm12	# UR[2]
	movsd	%xmm12, 56(%rsp)
	movapd	%xmm4, %xmm12
	mulsd	24(%r11), %xmm12	# UR[3]
	movsd	%xmm12, 64(%rsp)
	movapd	%xmm13, %xmm12
	mulsd	%xmm4, %xmm12
	mulsd	%xmm0, %xmm12
	addsd	48(%r11), %xmm12	# UR[4] = 0.5*rR*u2R + R[RHOE]
	movsd	%xmm12, 72(%rsp)

	# FR
	movsd	%xmm10, 120(%rsp)	# FR[0] = rR*uR
	movapd	%xmm10, %xmm0
	mulsd	%xmm5, %xmm0
	addsd	%xmm6, %xmm0		# FR[1] = FR[0]*uR + pR
	movsd	%xmm0, 128(%rsp)
	movapd	%xmm10, %xmm0
	mulsd	16(%r11), %xmm0		# FR[2]
	movsd	%xmm0, 136(%rsp)
	movapd	%xmm10, %xmm0
	mulsd	24(%r11), %xmm0		# FR[3]
	movsd	%xmm0, 144(%rsp)
	movapd	%xmm12, %xmm0
	addsd	%xmm6, %xmm0
	mulsd	%xmm5, %xmm0		# FR[4] = (UR[4]+pR)*uR
	movsd	%xmm0, 152(%rsp)

	/* hybrid branch taken when hybrid && (shock[f] || shock[f+1]) */
	testq	%r13, %r13
	jz	.Lstd
	movq	0(%r12), %rax
	orq	8(%r12), %rax
	jz	.Lstd

	# hybrid HLL
	ucomisd	%xmm14, %xmm9		# SL > 0 ?
	ja	.LstoreFL
	ucomisd	%xmm14, %xmm11		# SR < 0 ?
	jb	.LstoreFR
	movapd	%xmm11, %xmm7
	subsd	%xmm9, %xmm7		# SR - SL
	movapd	%xmm11, %xmm8
	mulsd	%xmm9, %xmm8		# SR*SL
	# F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])) / (SR-SL)
	movapd	%xmm11, %xmm0
	mulsd	80(%rsp), %xmm0
	movapd	%xmm9, %xmm1
	mulsd	120(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	40(%rsp), %xmm1
	subsd	0(%rsp), %xmm1
	mulsd	%xmm8, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 0(%r14)
	movapd	%xmm11, %xmm0
	mulsd	88(%rsp), %xmm0
	movapd	%xmm9, %xmm1
	mulsd	128(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	48(%rsp), %xmm1
	subsd	8(%rsp), %xmm1
	mulsd	%xmm8, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 8(%r14)
	movapd	%xmm11, %xmm0
	mulsd	96(%rsp), %xmm0
	movapd	%xmm9, %xmm1
	mulsd	136(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	56(%rsp), %xmm1
	subsd	16(%rsp), %xmm1
	mulsd	%xmm8, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 16(%r14)
	movapd	%xmm11, %xmm0
	mulsd	104(%rsp), %xmm0
	movapd	%xmm9, %xmm1
	mulsd	144(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	64(%rsp), %xmm1
	subsd	24(%rsp), %xmm1
	mulsd	%xmm8, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 24(%r14)
	movapd	%xmm11, %xmm0
	mulsd	112(%rsp), %xmm0
	movapd	%xmm9, %xmm1
	mulsd	152(%rsp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	72(%rsp), %xmm1
	subsd	32(%rsp), %xmm1
	mulsd	%xmm8, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, 32(%r14)
	jmp	.Lnext

.Lstd:
	ucomisd	%xmm14, %xmm9		# SL >= 0 ?
	jae	.LstoreFL

	# qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
	#     / (rR*(SR-uR) - rL*(SL-uL))
	movapd	%xmm11, %xmm0
	subsd	%xmm5, %xmm0		# SR-uR (nR)
	movapd	%xmm9, %xmm7
	subsd	%xmm2, %xmm7		# SL-uL (nL)
	movapd	%xmm4, %xmm8
	mulsd	%xmm5, %xmm8
	mulsd	%xmm0, %xmm8		# rR*uR*(SR-uR)
	movapd	%xmm1, %xmm10
	mulsd	%xmm2, %xmm10
	mulsd	%xmm7, %xmm10		# rL*uL*(SL-uL)
	subsd	%xmm10, %xmm8
	addsd	%xmm3, %xmm8
	subsd	%xmm6, %xmm8		# numerator
	movapd	%xmm4, %xmm10
	mulsd	%xmm0, %xmm10		# rR*(SR-uR)
	movapd	%xmm1, %xmm12
	mulsd	%xmm7, %xmm12		# rL*(SL-uL)
	subsd	%xmm12, %xmm10		# denominator
	divsd	%xmm10, %xmm8		# qs

	# ps = rL*nL*(qs-uL) + pL
	movapd	%xmm1, %xmm10
	mulsd	%xmm7, %xmm10		# rL*nL
	movapd	%xmm8, %xmm12
	subsd	%xmm2, %xmm12		# qs-uL
	mulsd	%xmm12, %xmm10
	addsd	%xmm3, %xmm10		# ps

	ucomisd	%xmm14, %xmm8		# qs >= 0 ?
	jae	.LstarL
	ucomisd	%xmm14, %xmm11		# SR >= 0 ?
	jae	.LstarR
	jmp	.LstoreFR

.LstarL:
	# left star state: S = SL; xmm7 = nL, xmm8 = qs, xmm10 = ps
	movapd	%xmm9, %xmm0
	subsd	%xmm8, %xmm0		# dL = SL - qs
	movsd	0(%rsp), %xmm4		# UL[0]
	mulsd	%xmm7, %xmm4
	divsd	%xmm0, %xmm4		# US[0] = UL[0]*nL/dL
	movapd	%xmm4, %xmm5
	mulsd	%xmm8, %xmm5		# US[1] = US[0]*qs
	movsd	16(%rsp), %xmm6
	mulsd	%xmm7, %xmm6
	divsd	%xmm0, %xmm6		# US[2] = UL[2]*nL/dL
	movsd	24(%rsp), %xmm12
	mulsd	%xmm7, %xmm12
	divsd	%xmm0, %xmm12		# US[3] = UL[3]*nL/dL
	movapd	%xmm10, %xmm1
	mulsd	%xmm8, %xmm1		# ps*qs
	movapd	%xmm3, %xmm11
	mulsd	%xmm2, %xmm11		# pL*uL
	subsd	%xmm11, %xmm1
	divsd	%xmm0, %xmm1		# (ps*qs - pL*uL)/dL
	movsd	32(%rsp), %xmm11
	mulsd	%xmm7, %xmm11
	divsd	%xmm0, %xmm11		# UL[4]*nL/dL
	addsd	%xmm1, %xmm11		# US[4]
	# F[v] = FL[v] + SL*(US[v]-UL[v])
	subsd	0(%rsp), %xmm4
	mulsd	%xmm9, %xmm4
	addsd	80(%rsp), %xmm4
	movsd	%xmm4, 0(%r14)
	subsd	8(%rsp), %xmm5
	mulsd	%xmm9, %xmm5
	addsd	88(%rsp), %xmm5
	movsd	%xmm5, 8(%r14)
	subsd	16(%rsp), %xmm6
	mulsd	%xmm9, %xmm6
	addsd	96(%rsp), %xmm6
	movsd	%xmm6, 16(%r14)
	subsd	24(%rsp), %xmm12
	mulsd	%xmm9, %xmm12
	addsd	104(%rsp), %xmm12
	movsd	%xmm12, 24(%r14)
	subsd	32(%rsp), %xmm11
	mulsd	%xmm9, %xmm11
	addsd	112(%rsp), %xmm11
	movsd	%xmm11, 32(%r14)
	jmp	.Lnext

.LstarR:
	# right star state: S = SR; xmm8 = qs, xmm10 = ps
	movapd	%xmm11, %xmm0
	subsd	%xmm8, %xmm0		# dR = SR - qs
	movapd	%xmm11, %xmm7
	subsd	%xmm5, %xmm7		# nR = SR - uR
	movsd	40(%rsp), %xmm4		# UR[0]
	mulsd	%xmm7, %xmm4
	divsd	%xmm0, %xmm4		# US[0] = UR[0]*nR/dR
	movapd	%xmm4, %xmm1
	mulsd	%xmm8, %xmm1		# US[1] = US[0]*qs
	movsd	56(%rsp), %xmm2
	mulsd	%xmm7, %xmm2
	divsd	%xmm0, %xmm2		# US[2] = UR[2]*nR/dR
	movsd	64(%rsp), %xmm3
	mulsd	%xmm7, %xmm3
	divsd	%xmm0, %xmm3		# US[3] = UR[3]*nR/dR
	movapd	%xmm10, %xmm12
	mulsd	%xmm8, %xmm12		# ps*qs
	movapd	%xmm6, %xmm9
	mulsd	%xmm5, %xmm9		# pR*uR
	subsd	%xmm9, %xmm12
	divsd	%xmm0, %xmm12		# (ps*qs - pR*uR)/dR
	movsd	72(%rsp), %xmm9
	mulsd	%xmm7, %xmm9
	divsd	%xmm0, %xmm9		# UR[4]*nR/dR
	addsd	%xmm12, %xmm9		# US[4]
	# F[v] = FR[v] + SR*(US[v]-UR[v])
	subsd	40(%rsp), %xmm4
	mulsd	%xmm11, %xmm4
	addsd	120(%rsp), %xmm4
	movsd	%xmm4, 0(%r14)
	subsd	48(%rsp), %xmm1
	mulsd	%xmm11, %xmm1
	addsd	128(%rsp), %xmm1
	movsd	%xmm1, 8(%r14)
	subsd	56(%rsp), %xmm2
	mulsd	%xmm11, %xmm2
	addsd	136(%rsp), %xmm2
	movsd	%xmm2, 16(%r14)
	subsd	64(%rsp), %xmm3
	mulsd	%xmm11, %xmm3
	addsd	144(%rsp), %xmm3
	movsd	%xmm3, 24(%r14)
	subsd	72(%rsp), %xmm9
	mulsd	%xmm11, %xmm9
	addsd	152(%rsp), %xmm9
	movsd	%xmm9, 32(%r14)
	jmp	.Lnext

.LstoreFL:
	movupd	80(%rsp), %xmm0
	movupd	%xmm0, 0(%r14)
	movupd	96(%rsp), %xmm0
	movupd	%xmm0, 16(%r14)
	movsd	112(%rsp), %xmm0
	movsd	%xmm0, 32(%r14)
	jmp	.Lnext

.LstoreFR:
	movupd	120(%rsp), %xmm0
	movupd	%xmm0, 0(%r14)
	movupd	136(%rsp), %xmm0
	movupd	%xmm0, 16(%r14)
	movsd	152(%rsp), %xmm0
	movsd	%xmm0, 32(%r14)
	jmp	.Lnext

.Lzero:
	xorpd	%xmm0, %xmm0
	movupd	%xmm0, 0(%r14)
	movupd	%xmm0, 16(%r14)
	movsd	%xmm0, 32(%r14)

.Lnext:
	addq	$56, %r10
	addq	$56, %r11
	addq	$8, %r12
	addq	$40, %r14
	subq	$1, %rbx
	jnz	.Lloop

	addq	$200, %rsp
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	spark_riemann, .-spark_riemann

	.section .rodata
	.align 8
.LChalf:
	.double	0.5

	.section .note.GNU-stack,"",@progbits
