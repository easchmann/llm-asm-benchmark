/* void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * System V AMD64: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid,
 *                 xmm0=tiny, r9=flux
 *
 * Pure SSE2 implementation.
 *
 * register use inside the face loop:
 *   rbx = f (face index)          r12 = n
 *   r13 = L  = qp + 7*f           r14 = R = qm + 7*(f+1)
 *   r15 = F  = flux + 5*f         rbp = shock + f
 *   rsi = hybrid
 *   xmm13 = 0.5   xmm14 = tiny    xmm15 = 0.0
 *
 * stack frame layout (relative to rsp):
 *    0.. 39  UL[5]
 *   40.. 79  UR[5]
 *   80..119  FL[5]
 *  120..159  FR[5]
 */

	.text
	.globl	spark_riemann
	.type	spark_riemann, @function
spark_riemann:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$264, %rsp

	movq	%rdi, %r12		/* n */
	movq	%rdx, %r13		/* L = qp */
	leaq	56(%rsi), %r14		/* R = qm + 7*(0+1) doubles */
	movq	%r9, %r15		/* F = flux */
	movq	%rcx, %rbp		/* shock */
	movq	%r8, %rsi		/* hybrid */
	xorl	%ebx, %ebx		/* f = 0 */

	movsd	%xmm0, %xmm14		/* tiny */
	xorps	%xmm15, %xmm15		/* 0.0 */
	movabs	$0x3FE0000000000000, %rax
	movq	%rax, %xmm13		/* 0.5 */

.Lface_loop:
	/* load the six quantities needed for the vacuum test / wave speeds */
	movsd	0(%r13), %xmm0		/* rL = L[DENS] */
	movsd	8(%r13), %xmm1		/* uL = L[VELX] */
	movsd	32(%r13), %xmm2		/* pL = L[PRES] */
	movsd	0(%r14), %xmm3		/* rR = R[DENS] */
	movsd	8(%r14), %xmm4		/* uR = R[VELX] */
	movsd	32(%r14), %xmm5		/* pR = R[PRES] */

	/* (x < tiny && x > 0) test for rL, rR, pL, pR */
	ucomisd	%xmm15, %xmm0
	jbe	1f			/* rL <= 0: no trigger */
	ucomisd	%xmm14, %xmm0
	jb	.Lzero_flux		/* 0 < rL < tiny */
1:
	ucomisd	%xmm15, %xmm3
	jbe	2f
	ucomisd	%xmm14, %xmm3
	jb	.Lzero_flux
2:
	ucomisd	%xmm15, %xmm2
	jbe	3f
	ucomisd	%xmm14, %xmm2
	jb	.Lzero_flux
3:
	ucomisd	%xmm15, %xmm5
	jbe	4f
	ucomisd	%xmm14, %xmm5
	jb	.Lzero_flux
4:
	/* sound speeds: cL = sqrt(gamL*pL/rL), cR = sqrt(gamR*pR/rR) */
	movsd	40(%r13), %xmm6		/* L[GAMC] */
	mulsd	%xmm2, %xmm6
	divsd	%xmm0, %xmm6
	sqrtsd	%xmm6, %xmm6		/* cL */
	movsd	40(%r14), %xmm7		/* R[GAMC] */
	mulsd	%xmm5, %xmm7
	divsd	%xmm3, %xmm7
	sqrtsd	%xmm7, %xmm7		/* cR */

	/* SL = min(uL-cL, uR-cR) -> xmm10 ; SR = max(uL+cL, uR+cR) -> xmm6 */
	movsd	%xmm1, %xmm8
	subsd	%xmm6, %xmm8		/* uL - cL */
	movsd	%xmm4, %xmm9
	subsd	%xmm7, %xmm9		/* uR - cR */
	movsd	%xmm8, %xmm10
	minsd	%xmm9, %xmm10		/* SL */
	movsd	%xmm1, %xmm11
	addsd	%xmm6, %xmm11		/* uL + cL */
	movsd	%xmm4, %xmm12
	addsd	%xmm7, %xmm12		/* uR + cR */
	movsd	%xmm11, %xmm6
	maxsd	%xmm12, %xmm6		/* SR */

	/* UL */
	movsd	%xmm0, 0(%rsp)		/* UL[0] = rL */
	movsd	8(%r13), %xmm7
	mulsd	%xmm7, %xmm7		/* vx^2 */
	movsd	16(%r13), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7		/* + vy^2 */
	movsd	24(%r13), %xmm9
	mulsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm7		/* + vz^2 : u2L */
	movsd	%xmm13, %xmm8
	mulsd	%xmm0, %xmm8
	mulsd	%xmm7, %xmm8
	addsd	48(%r13), %xmm8		/* 0.5*rL*u2L + L[RHOE] */
	movsd	%xmm8, 32(%rsp)		/* UL[4] */
	movsd	8(%r13), %xmm8
	mulsd	%xmm0, %xmm8
	movsd	%xmm8, 8(%rsp)		/* UL[1] = rL*vx */
	movsd	16(%r13), %xmm8
	mulsd	%xmm0, %xmm8
	movsd	%xmm8, 16(%rsp)		/* UL[2] = rL*vy */
	movsd	24(%r13), %xmm8
	mulsd	%xmm0, %xmm8
	movsd	%xmm8, 24(%rsp)		/* UL[3] = rL*vz */

	/* UR */
	movsd	%xmm3, 40(%rsp)		/* UR[0] = rR */
	movsd	8(%r14), %xmm7
	mulsd	%xmm7, %xmm7
	movsd	16(%r14), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7
	movsd	24(%r14), %xmm9
	mulsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm7		/* u2R */
	movsd	%xmm13, %xmm8
	mulsd	%xmm3, %xmm8
	mulsd	%xmm7, %xmm8
	addsd	48(%r14), %xmm8		/* 0.5*rR*u2R + R[RHOE] */
	movsd	%xmm8, 72(%rsp)		/* UR[4] */
	movsd	8(%r14), %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, 48(%rsp)		/* UR[1] */
	movsd	16(%r14), %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, 56(%rsp)		/* UR[2] */
	movsd	24(%r14), %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, 64(%rsp)		/* UR[3] */

	/* FL */
	movsd	%xmm0, %xmm8
	mulsd	%xmm1, %xmm8
	movsd	%xmm8, 80(%rsp)		/* FL[0] = rL*uL */
	movsd	%xmm8, %xmm9
	mulsd	%xmm1, %xmm9
	addsd	%xmm2, %xmm9
	movsd	%xmm9, 88(%rsp)		/* FL[1] = FL0*uL + pL */
	movsd	%xmm8, %xmm9
	mulsd	16(%r13), %xmm9
	movsd	%xmm9, 96(%rsp)		/* FL[2] = FL0*vyL */
	movsd	%xmm8, %xmm9
	mulsd	24(%r13), %xmm9
	movsd	%xmm9, 104(%rsp)	/* FL[3] = FL0*vzL */
	movsd	32(%rsp), %xmm9
	addsd	%xmm2, %xmm9
	mulsd	%xmm1, %xmm9
	movsd	%xmm9, 112(%rsp)	/* FL[4] = (UL4 + pL)*uL */

	/* FR */
	movsd	%xmm3, %xmm8
	mulsd	%xmm4, %xmm8
	movsd	%xmm8, 120(%rsp)	/* FR[0] = rR*uR */
	movsd	%xmm8, %xmm9
	mulsd	%xmm4, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, 128(%rsp)	/* FR[1] = FR0*uR + pR */
	movsd	%xmm8, %xmm9
	mulsd	16(%r14), %xmm9
	movsd	%xmm9, 136(%rsp)	/* FR[2] = FR0*vyR */
	movsd	%xmm8, %xmm9
	mulsd	24(%r14), %xmm9
	movsd	%xmm9, 144(%rsp)	/* FR[3] = FR0*vzR */
	movsd	72(%rsp), %xmm9
	addsd	%xmm5, %xmm9
	mulsd	%xmm4, %xmm9
	movsd	%xmm9, 152(%rsp)	/* FR[4] = (UR4 + pR)*uR */

	/* hybrid HLL branch: hybrid && (shock[f] || shock[f+1]) */
	testq	%rsi, %rsi
	je	.Lno_hybrid
	movq	0(%rbp), %rax
	orq	8(%rbp), %rax
	je	.Lno_hybrid

	ucomisd	%xmm15, %xmm10
	ja	.Lcopy_fl		/* SL > 0  -> F = FL */
	ucomisd	%xmm15, %xmm6
	jb	.Lcopy_fr		/* SR < 0  -> F = FR */

	/* F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])) / (SR-SL) */
	movsd	%xmm6, %xmm7
	subsd	%xmm10, %xmm7		/* SR - SL */
	movsd	%xmm6, %xmm8
	mulsd	%xmm10, %xmm8		/* SR * SL */

	movsd	%xmm6, %xmm9
	mulsd	80(%rsp), %xmm9		/* SR*FL[0] */
	movsd	%xmm10, %xmm11
	mulsd	120(%rsp), %xmm11	/* SL*FR[0] */
	subsd	%xmm11, %xmm9
	movsd	40(%rsp), %xmm11
	subsd	0(%rsp), %xmm11		/* UR[0]-UL[0] */
	mulsd	%xmm8, %xmm11
	addsd	%xmm11, %xmm9
	divsd	%xmm7, %xmm9
	movsd	%xmm9, 0(%r15)

	movsd	%xmm6, %xmm9
	mulsd	88(%rsp), %xmm9
	movsd	%xmm10, %xmm11
	mulsd	128(%rsp), %xmm11
	subsd	%xmm11, %xmm9
	movsd	48(%rsp), %xmm11
	subsd	8(%rsp), %xmm11
	mulsd	%xmm8, %xmm11
	addsd	%xmm11, %xmm9
	divsd	%xmm7, %xmm9
	movsd	%xmm9, 8(%r15)

	movsd	%xmm6, %xmm9
	mulsd	96(%rsp), %xmm9
	movsd	%xmm10, %xmm11
	mulsd	136(%rsp), %xmm11
	subsd	%xmm11, %xmm9
	movsd	56(%rsp), %xmm11
	subsd	16(%rsp), %xmm11
	mulsd	%xmm8, %xmm11
	addsd	%xmm11, %xmm9
	divsd	%xmm7, %xmm9
	movsd	%xmm9, 16(%r15)

	movsd	%xmm6, %xmm9
	mulsd	104(%rsp), %xmm9
	movsd	%xmm10, %xmm11
	mulsd	144(%rsp), %xmm11
	subsd	%xmm11, %xmm9
	movsd	64(%rsp), %xmm11
	subsd	24(%rsp), %xmm11
	mulsd	%xmm8, %xmm11
	addsd	%xmm11, %xmm9
	divsd	%xmm7, %xmm9
	movsd	%xmm9, 24(%r15)

	movsd	%xmm6, %xmm9
	mulsd	112(%rsp), %xmm9
	movsd	%xmm10, %xmm11
	mulsd	152(%rsp), %xmm11
	subsd	%xmm11, %xmm9
	movsd	72(%rsp), %xmm11
	subsd	32(%rsp), %xmm11
	mulsd	%xmm8, %xmm11
	addsd	%xmm11, %xmm9
	divsd	%xmm7, %xmm9
	movsd	%xmm9, 32(%r15)
	jmp	.Lnext

.Lno_hybrid:
	ucomisd	%xmm15, %xmm10
	jae	.Lcopy_fl		/* SL >= 0 -> F = FL */

	/* qs = (rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR)
	 *    / (rR*(SR-uR) - rL*(SL-uL))                             */
	movsd	%xmm6, %xmm7
	subsd	%xmm4, %xmm7		/* nR = SR - uR */
	movsd	%xmm10, %xmm8
	subsd	%xmm1, %xmm8		/* nL = SL - uL */
	movsd	%xmm3, %xmm9
	mulsd	%xmm4, %xmm9
	mulsd	%xmm7, %xmm9		/* rR*uR*(SR-uR) */
	movsd	%xmm0, %xmm11
	mulsd	%xmm1, %xmm11
	mulsd	%xmm8, %xmm11		/* rL*uL*(SL-uL) */
	subsd	%xmm11, %xmm9
	addsd	%xmm2, %xmm9
	subsd	%xmm5, %xmm9		/* numerator */
	movsd	%xmm3, %xmm11
	mulsd	%xmm7, %xmm11		/* rR*(SR-uR) */
	movsd	%xmm0, %xmm12
	mulsd	%xmm8, %xmm12		/* rL*(SL-uL) */
	subsd	%xmm12, %xmm11		/* denominator */
	divsd	%xmm11, %xmm9		/* qs */

	/* ps = rL*nL*(qs-uL) + pL */
	movsd	%xmm0, %xmm11
	mulsd	%xmm8, %xmm11		/* rL*nL */
	movsd	%xmm9, %xmm12
	subsd	%xmm1, %xmm12		/* qs-uL */
	mulsd	%xmm12, %xmm11
	addsd	%xmm2, %xmm11		/* ps */

	ucomisd	%xmm15, %xmm9
	jae	.Lstar_left		/* qs >= 0 */
	ucomisd	%xmm15, %xmm6
	jae	.Lstar_right		/* SR >= 0 */
	jmp	.Lcopy_fr		/* else F = FR */

	/* left star state: S = SL, dL = SL - qs, side = L */
.Lstar_left:
	movsd	%xmm10, %xmm7		/* S = SL */
	movsd	%xmm10, %xmm12
	subsd	%xmm9, %xmm12		/* dL = SL - qs */

	movsd	0(%rsp), %xmm0
	mulsd	%xmm8, %xmm0
	divsd	%xmm12, %xmm0		/* US0 = UL[0]*nL/dL */
	movsd	%xmm0, %xmm3		/* keep US0 */
	subsd	0(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	80(%rsp), %xmm0		/* FL[0] + S*(US0-UL[0]) */
	movsd	%xmm0, 0(%r15)

	movsd	%xmm3, %xmm0
	mulsd	%xmm9, %xmm0		/* US1 = US0*qs */
	subsd	8(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	88(%rsp), %xmm0
	movsd	%xmm0, 8(%r15)

	movsd	16(%rsp), %xmm0
	mulsd	%xmm8, %xmm0
	divsd	%xmm12, %xmm0		/* US2 */
	subsd	16(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	96(%rsp), %xmm0
	movsd	%xmm0, 16(%r15)

	movsd	24(%rsp), %xmm0
	mulsd	%xmm8, %xmm0
	divsd	%xmm12, %xmm0		/* US3 */
	subsd	24(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	104(%rsp), %xmm0
	movsd	%xmm0, 24(%r15)

	movsd	32(%rsp), %xmm0
	mulsd	%xmm8, %xmm0
	divsd	%xmm12, %xmm0		/* UL[4]*nL/dL */
	movsd	%xmm11, %xmm3
	mulsd	%xmm9, %xmm3		/* ps*qs */
	movsd	%xmm2, %xmm4
	mulsd	%xmm1, %xmm4		/* pL*uL */
	subsd	%xmm4, %xmm3
	divsd	%xmm12, %xmm3		/* (ps*qs - pL*uL)/dL */
	addsd	%xmm3, %xmm0		/* US4 */
	subsd	32(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	112(%rsp), %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Lnext

	/* right star state: S = SR, dR = SR - qs, side = R */
.Lstar_right:
	movsd	%xmm6, %xmm12
	subsd	%xmm9, %xmm12		/* dR = SR - qs (S = SR = xmm6) */

	movsd	40(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	divsd	%xmm12, %xmm0		/* US0 = UR[0]*nR/dR */
	movsd	%xmm0, %xmm3		/* keep US0 */
	subsd	40(%rsp), %xmm0
	mulsd	%xmm6, %xmm0
	addsd	120(%rsp), %xmm0	/* FR[0] + S*(US0-UR[0]) */
	movsd	%xmm0, 0(%r15)

	movsd	%xmm3, %xmm0
	mulsd	%xmm9, %xmm0		/* US1 = US0*qs */
	subsd	48(%rsp), %xmm0
	mulsd	%xmm6, %xmm0
	addsd	128(%rsp), %xmm0
	movsd	%xmm0, 8(%r15)

	movsd	56(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	divsd	%xmm12, %xmm0		/* US2 */
	subsd	56(%rsp), %xmm0
	mulsd	%xmm6, %xmm0
	addsd	136(%rsp), %xmm0
	movsd	%xmm0, 16(%r15)

	movsd	64(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	divsd	%xmm12, %xmm0		/* US3 */
	subsd	64(%rsp), %xmm0
	mulsd	%xmm6, %xmm0
	addsd	144(%rsp), %xmm0
	movsd	%xmm0, 24(%r15)

	movsd	72(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	divsd	%xmm12, %xmm0		/* UR[4]*nR/dR */
	movsd	%xmm11, %xmm3
	mulsd	%xmm9, %xmm3		/* ps*qs */
	movsd	%xmm5, %xmm2
	mulsd	%xmm4, %xmm2		/* pR*uR */
	subsd	%xmm2, %xmm3
	divsd	%xmm12, %xmm3		/* (ps*qs - pR*uR)/dR */
	addsd	%xmm3, %xmm0		/* US4 */
	subsd	72(%rsp), %xmm0
	mulsd	%xmm6, %xmm0
	addsd	152(%rsp), %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Lnext

.Lcopy_fl:
	movsd	80(%rsp), %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	88(%rsp), %xmm0
	movsd	%xmm0, 8(%r15)
	movsd	96(%rsp), %xmm0
	movsd	%xmm0, 16(%r15)
	movsd	104(%rsp), %xmm0
	movsd	%xmm0, 24(%r15)
	movsd	112(%rsp), %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Lnext

.Lcopy_fr:
	movsd	120(%rsp), %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	128(%rsp), %xmm0
	movsd	%xmm0, 8(%r15)
	movsd	136(%rsp), %xmm0
	movsd	%xmm0, 16(%r15)
	movsd	144(%rsp), %xmm0
	movsd	%xmm0, 24(%r15)
	movsd	152(%rsp), %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Lnext

.Lzero_flux:
	movsd	%xmm15, 0(%r15)
	movsd	%xmm15, 8(%r15)
	movsd	%xmm15, 16(%r15)
	movsd	%xmm15, 24(%r15)
	movsd	%xmm15, 32(%r15)

.Lnext:
	addq	$56, %r13		/* L += 7 doubles */
	addq	$56, %r14		/* R += 7 doubles */
	addq	$40, %r15		/* F += 5 doubles */
	addq	$8, %rbp		/* shock++ */
	incq	%rbx
	cmpq	%r12, %rbx
	jle	.Lface_loop		/* f <= n */

	addq	$264, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	spark_riemann, .-spark_riemann
	.section	.note.GNU-stack,"",@progbits
