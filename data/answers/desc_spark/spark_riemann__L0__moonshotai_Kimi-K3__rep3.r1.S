	.section .rodata
	.p2align 3
.LC_half:
	.double	0.5

	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

# void spark_riemann(long n, const double *qm, const double *qp,
#                    const long *shock, long hybrid, double tiny, double *flux)
#
# rdi = n      rsi = qm     rdx = qp     rcx = shock
# r8  = hybrid xmm0 = tiny  r9  = flux
#
# Local stack frame (288 bytes):
#   0-39   UL[0..4]
#  40-79   UR[0..4]
#  80-119  FL[0..4]
# 120-159  FR[0..4]
# 160-199  US[0..4]
# 200 SL, 208 SR, 216 nL, 224 nR
# 232 qs, 240 dL, 248 dR, 256 ps

spark_riemann:
	subq	$288, %rsp

	movapd	%xmm0, %xmm13         # tiny
	xorpd	%xmm15, %xmm15        # constant 0.0
	xorl	%r10d, %r10d          # f = 0
	addq	$56, %rsi             # R initial state is qm + 7 doubles

	.p2align 4,,15
.Lface_loop:
	# rdx points at L state (qp + 7f), rsi points at R state (qm + 7(f+1)).
	movsd	(%rdx), %xmm1         # rL
	movsd	8(%rdx), %xmm2        # uL
	movsd	32(%rdx), %xmm3       # pL
	movsd	(%rsi), %xmm4         # rR
	movsd	8(%rsi), %xmm5        # uR
	movsd	32(%rsi), %xmm6       # pR

	# Near-vacuum test: (rL < tiny && rL > 0) or the same for rR, pL, pR.
	# NaN fails the test silently; each value below tiny must also exceed 0.
	ucomisd	%xmm13, %xmm1
	jp	.Lcheck_rR
	jnb	.Lcheck_rR
	ucomisd	%xmm15, %xmm1
	ja	.Lzero_flux

.Lcheck_rR:
	ucomisd	%xmm13, %xmm4
	jp	.Lcheck_pL
	jnb	.Lcheck_pL
	ucomisd	%xmm15, %xmm4
	ja	.Lzero_flux

.Lcheck_pL:
	ucomisd	%xmm13, %xmm3
	jp	.Lcheck_pR
	jnb	.Lcheck_pR
	ucomisd	%xmm15, %xmm3
	ja	.Lzero_flux

.Lcheck_pR:
	ucomisd	%xmm13, %xmm6
	jp	.Lcompute_waves
	jnb	.Lcompute_waves
	ucomisd	%xmm15, %xmm6
	ja	.Lzero_flux

.Lcompute_waves:
	# cL = sqrt(gammaL * pL / rL)
	movsd	40(%rdx), %xmm7
	mulsd	%xmm3, %xmm7
	divsd	%xmm1, %xmm7
	sqrtsd	%xmm7, %xmm7

	# cR = sqrt(gammaR * pR / rR)
	movsd	40(%rsi), %xmm10
	mulsd	%xmm6, %xmm10
	divsd	%xmm4, %xmm10
	sqrtsd	%xmm10, %xmm10

	# SL = min(uL-cL, uR-cR), SR = max(uL+cL, uR+cR)
	movapd	%xmm2, %xmm8
	subsd	%xmm7, %xmm8
	movapd	%xmm5, %xmm9
	subsd	%xmm10, %xmm9
	minsd	%xmm9, %xmm8
	movsd	%xmm8, 200(%rsp)

	movapd	%xmm2, %xmm11
	addsd	%xmm7, %xmm11
	movapd	%xmm5, %xmm12
	addsd	%xmm10, %xmm12
	maxsd	%xmm12, %xmm11
	movsd	%xmm11, 208(%rsp)

	# u2L = vxL^2 + vyL^2 + vzL^2
	movapd	%xmm2, %xmm7
	mulsd	%xmm7, %xmm7
	movsd	16(%rdx), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7
	movsd	24(%rdx), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7

	# UL = rL * (1, vxL, vyL, vzL); UL[4] = 0.5*rL*u2L + rhoeL
	movsd	%xmm1, 0(%rsp)
	movapd	%xmm1, %xmm8
	mulsd	%xmm2, %xmm8
	movsd	%xmm8, 8(%rsp)

	movsd	16(%rdx), %xmm9
	movapd	%xmm1, %xmm8
	mulsd	%xmm9, %xmm8
	movsd	%xmm8, 16(%rsp)

	movsd	24(%rdx), %xmm9
	movapd	%xmm1, %xmm8
	mulsd	%xmm9, %xmm8
	movsd	%xmm8, 24(%rsp)

	movsd	.LC_half(%rip), %xmm8
	mulsd	%xmm1, %xmm8
	mulsd	%xmm7, %xmm8
	addsd	48(%rdx), %xmm8
	movsd	%xmm8, 32(%rsp)

	# u2R = vxR^2 + vyR^2 + vzR^2
	movapd	%xmm5, %xmm7
	mulsd	%xmm7, %xmm7
	movsd	16(%rsi), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7
	movsd	24(%rsi), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7

	# UR = rR * (1, vxR, vyR, vzR); UR[4] = 0.5*rR*u2R + rhoeR
	movsd	%xmm4, 40(%rsp)
	movapd	%xmm4, %xmm8
	mulsd	%xmm5, %xmm8
	movsd	%xmm8, 48(%rsp)

	movsd	16(%rsi), %xmm9
	movapd	%xmm4, %xmm8
	mulsd	%xmm9, %xmm8
	movsd	%xmm8, 56(%rsp)

	movsd	24(%rsi), %xmm9
	movapd	%xmm4, %xmm8
	mulsd	%xmm9, %xmm8
	movsd	%xmm8, 64(%rsp)

	movsd	.LC_half(%rip), %xmm8
	mulsd	%xmm4, %xmm8
	mulsd	%xmm7, %xmm8
	addsd	48(%rsi), %xmm8
	movsd	%xmm8, 72(%rsp)

	# FL (physical flux of the L state)
	movapd	%xmm1, %xmm7
	mulsd	%xmm2, %xmm7           # FL[0] = rL*uL
	movsd	%xmm7, 80(%rsp)

	movapd	%xmm7, %xmm8
	mulsd	%xmm2, %xmm8
	addsd	%xmm3, %xmm8           # FL[1] = FL[0]*uL + pL
	movsd	%xmm8, 88(%rsp)

	movsd	16(%rdx), %xmm9
	movapd	%xmm7, %xmm8
	mulsd	%xmm9, %xmm8           # FL[2] = FL[0]*vyL
	movsd	%xmm8, 96(%rsp)

	movsd	24(%rdx), %xmm9
	movapd	%xmm7, %xmm8
	mulsd	%xmm9, %xmm8           # FL[3] = FL[0]*vzL
	movsd	%xmm8, 104(%rsp)

	movsd	32(%rsp), %xmm8
	addsd	%xmm3, %xmm8
	mulsd	%xmm2, %xmm8           # FL[4] = (UL[4]+pL)*uL
	movsd	%xmm8, 112(%rsp)

	# FR (physical flux of the R state)
	movapd	%xmm4, %xmm7
	mulsd	%xmm5, %xmm7           # FR[0] = rR*uR
	movsd	%xmm7, 120(%rsp)

	movapd	%xmm7, %xmm8
	mulsd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8           # FR[1] = FR[0]*uR + pR
	movsd	%xmm8, 128(%rsp)

	movsd	16(%rsi), %xmm9
	movapd	%xmm7, %xmm8
	mulsd	%xmm9, %xmm8           # FR[2] = FR[0]*vyR
	movsd	%xmm8, 136(%rsp)

	movsd	24(%rsi), %xmm9
	movapd	%xmm7, %xmm8
	mulsd	%xmm9, %xmm8           # FR[3] = FR[0]*vzR
	movsd	%xmm8, 144(%rsp)

	movsd	72(%rsp), %xmm8
	addsd	%xmm6, %xmm8
	mulsd	%xmm5, %xmm8           # FR[4] = (UR[4]+pR)*uR
	movsd	%xmm8, 152(%rsp)

	# hybrid solver chosen when hybrid != 0 and (shock[f] || shock[f+1])
	testq	%r8, %r8
	je	.Lnon_hybrid
	cmpq	$0, (%rcx)
	jne	.Lhybrid_branch
	cmpq	$0, 8(%rcx)
	jne	.Lhybrid_branch

.Lnon_hybrid:
	movsd	200(%rsp), %xmm8       # SL
	ucomisd	%xmm15, %xmm8
	jae	.Lcopy_FL              # SL >= 0: pure L flux

	movsd	208(%rsp), %xmm9       # SR

	# nL = SL - uL, nR = SR - uR
	movapd	%xmm8, %xmm10
	subsd	%xmm2, %xmm10
	movsd	%xmm10, 216(%rsp)

	movapd	%xmm9, %xmm11
	subsd	%xmm5, %xmm11
	movsd	%xmm11, 224(%rsp)

	# qs = (rR*uR*nR - rL*uL*nL + pL - pR) / (rR*nR - rL*nL)
	movapd	%xmm4, %xmm7
	mulsd	%xmm5, %xmm7
	mulsd	%xmm11, %xmm7

	movapd	%xmm1, %xmm12
	mulsd	%xmm2, %xmm12
	mulsd	%xmm10, %xmm12

	subsd	%xmm12, %xmm7
	addsd	%xmm3, %xmm7
	subsd	%xmm6, %xmm7

	movapd	%xmm4, %xmm12
	mulsd	%xmm11, %xmm12
	movapd	%xmm1, %xmm14
	mulsd	%xmm10, %xmm14
	subsd	%xmm14, %xmm12

	divsd	%xmm12, %xmm7          # qs
	movsd	%xmm7, 232(%rsp)

	# dL = SL - qs, dR = SR - qs
	movapd	%xmm8, %xmm10
	subsd	%xmm7, %xmm10
	movsd	%xmm10, 240(%rsp)

	movapd	%xmm9, %xmm11
	subsd	%xmm7, %xmm11
	movsd	%xmm11, 248(%rsp)

	# ps = rL*nL*(qs - uL) + pL
	movsd	216(%rsp), %xmm12
	movapd	%xmm1, %xmm14
	mulsd	%xmm12, %xmm14
	movapd	%xmm7, %xmm0
	subsd	%xmm2, %xmm0
	mulsd	%xmm0, %xmm14
	addsd	%xmm3, %xmm14
	movsd	%xmm14, 256(%rsp)

	ucomisd	%xmm15, %xmm7
	jae	.Lstar_left            # qs >= 0

	movsd	208(%rsp), %xmm9
	ucomisd	%xmm15, %xmm9
	jae	.Lstar_right           # SR >= 0
	jmp	.Lcopy_FR              # both negative: pure R flux

.Lstar_left:
	# US[0] = UL[0]*nL/dL ; US[1] = US[0]*qs
	movsd	0(%rsp), %xmm0
	mulsd	216(%rsp), %xmm0
	divsd	240(%rsp), %xmm0
	movsd	%xmm0, 160(%rsp)

	movapd	%xmm0, %xmm10
	mulsd	%xmm7, %xmm10
	movsd	%xmm10, 168(%rsp)

	# US[2] = UL[2]*nL/dL ; US[3] = UL[3]*nL/dL
	movsd	16(%rsp), %xmm10
	mulsd	216(%rsp), %xmm10
	divsd	240(%rsp), %xmm10
	movsd	%xmm10, 176(%rsp)

	movsd	24(%rsp), %xmm11
	mulsd	216(%rsp), %xmm11
	divsd	240(%rsp), %xmm11
	movsd	%xmm11, 184(%rsp)

	# US[4] = UL[4]*nL/dL + (ps*qs - pL*uL)/dL
	movsd	32(%rsp), %xmm10
	mulsd	216(%rsp), %xmm10
	divsd	240(%rsp), %xmm10

	movsd	256(%rsp), %xmm11
	mulsd	%xmm7, %xmm11
	movapd	%xmm3, %xmm12
	mulsd	%xmm2, %xmm12
	subsd	%xmm12, %xmm11
	divsd	240(%rsp), %xmm11
	addsd	%xmm11, %xmm10
	movsd	%xmm10, 192(%rsp)

	# F[v] = FL[v] + SL*(US[v] - UL[v])
	movsd	160(%rsp), %xmm10
	subsd	0(%rsp), %xmm10
	movapd	%xmm8, %xmm0
	mulsd	%xmm10, %xmm0
	addsd	80(%rsp), %xmm0
	movsd	%xmm0, (%r9)

	movsd	168(%rsp), %xmm10
	subsd	8(%rsp), %xmm10
	movapd	%xmm8, %xmm0
	mulsd	%xmm10, %xmm0
	addsd	88(%rsp), %xmm0
	movsd	%xmm0, 8(%r9)

	movsd	176(%rsp), %xmm10
	subsd	16(%rsp), %xmm10
	movapd	%xmm8, %xmm0
	mulsd	%xmm10, %xmm0
	addsd	96(%rsp), %xmm0
	movsd	%xmm0, 16(%r9)

	movsd	184(%rsp), %xmm10
	subsd	24(%rsp), %xmm10
	movapd	%xmm8, %xmm0
	mulsd	%xmm10, %xmm0
	addsd	104(%rsp), %xmm0
	movsd	%xmm0, 24(%r9)

	movsd	192(%rsp), %xmm10
	subsd	32(%rsp), %xmm10
	movapd	%xmm8, %xmm0
	mulsd	%xmm10, %xmm0
	addsd	112(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext_face

.Lstar_right:
	# US[0] = UR[0]*nR/dR ; US[1] = US[0]*qs
	movsd	40(%rsp), %xmm0
	mulsd	224(%rsp), %xmm0
	divsd	248(%rsp), %xmm0
	movsd	%xmm0, 160(%rsp)

	movapd	%xmm0, %xmm10
	mulsd	%xmm7, %xmm10
	movsd	%xmm10, 168(%rsp)

	# US[2] = UR[2]*nR/dR ; US[3] = UR[3]*nR/dR
	movsd	56(%rsp), %xmm10
	mulsd	224(%rsp), %xmm10
	divsd	248(%rsp), %xmm10
	movsd	%xmm10, 176(%rsp)

	movsd	64(%rsp), %xmm11
	mulsd	224(%rsp), %xmm11
	divsd	248(%rsp), %xmm11
	movsd	%xmm11, 184(%rsp)

	# US[4] = UR[4]*nR/dR + (ps*qs - pR*uR)/dR
	movsd	72(%rsp), %xmm10
	mulsd	224(%rsp), %xmm10
	divsd	248(%rsp), %xmm10

	movsd	256(%rsp), %xmm11
	mulsd	%xmm7, %xmm11
	movapd	%xmm6, %xmm12
	mulsd	%xmm5, %xmm12
	subsd	%xmm12, %xmm11
	divsd	248(%rsp), %xmm11
	addsd	%xmm11, %xmm10
	movsd	%xmm10, 192(%rsp)

	# F[v] = FR[v] + SR*(US[v] - UR[v])
	movsd	160(%rsp), %xmm10
	subsd	40(%rsp), %xmm10
	movapd	%xmm9, %xmm0
	mulsd	%xmm10, %xmm0
	addsd	120(%rsp), %xmm0
	movsd	%xmm0, (%r9)

	movsd	168(%rsp), %xmm10
	subsd	48(%rsp), %xmm10
	movapd	%xmm9, %xmm0
	mulsd	%xmm10, %xmm0
	addsd	128(%rsp), %xmm0
	movsd	%xmm0, 8(%r9)

	movsd	176(%rsp), %xmm10
	subsd	56(%rsp), %xmm10
	movapd	%xmm9, %xmm0
	mulsd	%xmm10, %xmm0
	addsd	136(%rsp), %xmm0
	movsd	%xmm0, 16(%r9)

	movsd	184(%rsp), %xmm10
	subsd	64(%rsp), %xmm10
	movapd	%xmm9, %xmm0
	mulsd	%xmm10, %xmm0
	addsd	144(%rsp), %xmm0
	movsd	%xmm0, 24(%r9)

	movsd	192(%rsp), %xmm10
	subsd	72(%rsp), %xmm10
	movapd	%xmm9, %xmm0
	mulsd	%xmm10, %xmm0
	addsd	152(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext_face

.Lhybrid_branch:
	movsd	200(%rsp), %xmm8       # SL
	ucomisd	%xmm15, %xmm8
	ja	.Lcopy_FL              # SL > 0

	movsd	208(%rsp), %xmm9       # SR
	ucomisd	%xmm15, %xmm9
	jp	.Lhybrid_hll           # NaN: take HLL average
	jb	.Lcopy_FR              # SR < 0

.Lhybrid_hll:
	# F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])) / (SR-SL)
	movapd	%xmm9, %xmm10
	mulsd	%xmm8, %xmm10          # SR*SL
	movapd	%xmm9, %xmm11
	subsd	%xmm8, %xmm11          # SR-SL

	movsd	40(%rsp), %xmm12
	subsd	0(%rsp), %xmm12
	movapd	%xmm10, %xmm14
	mulsd	%xmm12, %xmm14
	movapd	%xmm9, %xmm7
	mulsd	80(%rsp), %xmm7
	movapd	%xmm8, %xmm12
	mulsd	120(%rsp), %xmm12
	subsd	%xmm12, %xmm7
	addsd	%xmm14, %xmm7
	divsd	%xmm11, %xmm7
	movsd	%xmm7, (%r9)

	movsd	48(%rsp), %xmm12
	subsd	8(%rsp), %xmm12
	movapd	%xmm10, %xmm14
	mulsd	%xmm12, %xmm14
	movapd	%xmm9, %xmm7
	mulsd	88(%rsp), %xmm7
	movapd	%xmm8, %xmm12
	mulsd	128(%rsp), %xmm12
	subsd	%xmm12, %xmm7
	addsd	%xmm14, %xmm7
	divsd	%xmm11, %xmm7
	movsd	%xmm7, 8(%r9)

	movsd	56(%rsp), %xmm12
	subsd	16(%rsp), %xmm12
	movapd	%xmm10, %xmm14
	mulsd	%xmm12, %xmm14
	movapd	%xmm9, %xmm7
	mulsd	96(%rsp), %xmm7
	movapd	%xmm8, %xmm12
	mulsd	136(%rsp), %xmm12
	subsd	%xmm12, %xmm7
	addsd	%xmm14, %xmm7
	divsd	%xmm11, %xmm7
	movsd	%xmm7, 16(%r9)

	movsd	64(%rsp), %xmm12
	subsd	24(%rsp), %xmm12
	movapd	%xmm10, %xmm14
	mulsd	%xmm12, %xmm14
	movapd	%xmm9, %xmm7
	mulsd	104(%rsp), %xmm7
	movapd	%xmm8, %xmm12
	mulsd	144(%rsp), %xmm12
	subsd	%xmm12, %xmm7
	addsd	%xmm14, %xmm7
	divsd	%xmm11, %xmm7
	movsd	%xmm7, 24(%r9)

	movsd	72(%rsp), %xmm12
	subsd	32(%rsp), %xmm12
	movapd	%xmm10, %xmm14
	mulsd	%xmm12, %xmm14
	movapd	%xmm9, %xmm7
	mulsd	112(%rsp), %xmm7
	movapd	%xmm8, %xmm12
	mulsd	152(%rsp), %xmm12
	subsd	%xmm12, %xmm7
	addsd	%xmm14, %xmm7
	divsd	%xmm11, %xmm7
	movsd	%xmm7, 32(%r9)
	jmp	.Lnext_face

.Lcopy_FL:
	movsd	80(%rsp), %xmm0
	movsd	%xmm0, (%r9)
	movsd	88(%rsp), %xmm0
	movsd	%xmm0, 8(%r9)
	movsd	96(%rsp), %xmm0
	movsd	%xmm0, 16(%r9)
	movsd	104(%rsp), %xmm0
	movsd	%xmm0, 24(%r9)
	movsd	112(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext_face

.Lcopy_FR:
	movsd	120(%rsp), %xmm0
	movsd	%xmm0, (%r9)
	movsd	128(%rsp), %xmm0
	movsd	%xmm0, 8(%r9)
	movsd	136(%rsp), %xmm0
	movsd	%xmm0, 16(%r9)
	movsd	144(%rsp), %xmm0
	movsd	%xmm0, 24(%r9)
	movsd	152(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext_face

.Lzero_flux:
	movsd	%xmm15, (%r9)
	movsd	%xmm15, 8(%r9)
	movsd	%xmm15, 16(%r9)
	movsd	%xmm15, 24(%r9)
	movsd	%xmm15, 32(%r9)

.Lnext_face:
	addq	$56, %rdx              # advance L state
	addq	$56, %rsi              # advance R state
	addq	$40, %r9               # advance flux
	addq	$8, %rcx               # advance shock flag
	incq	%r10
	cmpq	%rdi, %r10
	jle	.Lface_loop

	addq	$288, %rsp
	ret

	.size	spark_riemann, .-spark_riemann
	.section	.note.GNU-stack,"",@progbits
