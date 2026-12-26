/* spark_riemann: SPARK-style HLLC-type Riemann flux at n+1 faces.
 * SysV AMD64 ABI. Scalar SSE2 only; no calls. */

	.section .rodata
	.align	8
.Lhalf:
	.double	0.5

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
	subq	$216, %rsp			/* scratch: UL 0..32, UR 40..72, FL 80..112, FR 120..152, US 160..192, hybrid 200 */

	/* args: rdi=n, rsi=qm, rdx=qp, rcx=shock, r8=hybrid, xmm0=tiny, r9=flux */
	movq	%r8, 200(%rsp)
	movapd	%xmm0, %xmm15		/* tiny */
	xorpd	%xmm14, %xmm14		/* 0.0 */
	movq	%rdi, %r12		/* n */
	leaq	56(%rsi), %r13		/* R = qm + 7*(f+1) */
	movq	%rdx, %r14		/* L = qp + 7*f */
	movq	%rcx, %r15		/* shock + f (advances by 8 bytes) */
	movq	%r9, %rbp		/* F = flux + 5*f */
	xorl	%ebx, %ebx		/* f = 0 */

.Lloop:
	cmpq	%r12, %rbx
	jg	.Ldone

	movsd	0(%r14), %xmm0		/* rL */
	movsd	8(%r14), %xmm1		/* uL */
	movsd	32(%r14), %xmm2		/* pL */
	movsd	0(%r13), %xmm3		/* rR */
	movsd	8(%r13), %xmm4		/* uR */
	movsd	32(%r13), %xmm5		/* pR */

	/* tiny test: (x < tiny && x > 0) for rL, pL, rR, pR */
	ucomisd	%xmm0, %xmm15
	jbe	.Lt0
	ucomisd	%xmm14, %xmm0
	ja	.Lzero
.Lt0:
	ucomisd	%xmm2, %xmm15
	jbe	.Lt1
	ucomisd	%xmm14, %xmm2
	ja	.Lzero
.Lt1:
	ucomisd	%xmm3, %xmm15
	jbe	.Lt2
	ucomisd	%xmm14, %xmm3
	ja	.Lzero
.Lt2:
	ucomisd	%xmm5, %xmm15
	jbe	.Lt3
	ucomisd	%xmm14, %xmm5
	ja	.Lzero
.Lt3:

	/* cL = sqrt(gL*pL/rL) -> xmm6 ; cR = sqrt(gR*pR/rR) -> xmm7 */
	movsd	40(%r14), %xmm6
	mulsd	%xmm2, %xmm6
	divsd	%xmm0, %xmm6
	sqrtsd	%xmm6, %xmm6
	movsd	40(%r13), %xmm7
	mulsd	%xmm5, %xmm7
	divsd	%xmm3, %xmm7
	sqrtsd	%xmm7, %xmm7

	/* SL = (uL-cL < uR-cR) ? uL-cL : uR-cR  -> xmm10 */
	movapd	%xmm1, %xmm8
	subsd	%xmm6, %xmm8		/* a = uL-cL */
	movapd	%xmm4, %xmm9
	subsd	%xmm7, %xmm9		/* b = uR-cR */
	movapd	%xmm8, %xmm10
	minsd	%xmm9, %xmm10		/* SL */

	/* SR = (uL+cL > uR+cR) ? uL+cL : uR+cR  -> xmm13 */
	movapd	%xmm1, %xmm11
	addsd	%xmm6, %xmm11		/* c = uL+cL */
	movapd	%xmm4, %xmm12
	addsd	%xmm7, %xmm12		/* d = uR+cR */
	movapd	%xmm11, %xmm13
	maxsd	%xmm12, %xmm13		/* SR */

	/* ---- left state: UL -> 0..32, FL -> 80..112 ---- */
	movsd	%xmm0, 0(%rsp)			/* UL[0] = rL */
	movapd	%xmm0, %xmm8
	mulsd	%xmm1, %xmm8
	movsd	%xmm8, 8(%rsp)			/* UL[1] = rL*uL */
	movsd	16(%r14), %xmm8
	mulsd	%xmm0, %xmm8
	movsd	%xmm8, 16(%rsp)			/* UL[2] = rL*vy */
	movsd	24(%r14), %xmm8
	mulsd	%xmm0, %xmm8
	movsd	%xmm8, 24(%rsp)			/* UL[3] = rL*vz */
	movapd	%xmm1, %xmm11
	mulsd	%xmm1, %xmm11
	movsd	16(%r14), %xmm9
	mulsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm11
	movsd	24(%r14), %xmm9
	mulsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm11			/* u2L */
	movapd	%xmm0, %xmm12
	mulsd	.Lhalf(%rip), %xmm12
	mulsd	%xmm11, %xmm12
	addsd	48(%r14), %xmm12		/* UL[4] = 0.5*rL*u2L + RHOE */
	movsd	%xmm12, 32(%rsp)
	movapd	%xmm0, %xmm8
	mulsd	%xmm1, %xmm8			/* FL[0] = rL*uL */
	movsd	%xmm8, 80(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	%xmm1, %xmm9
	addsd	%xmm2, %xmm9
	movsd	%xmm9, 88(%rsp)			/* FL[1] */
	movsd	16(%r14), %xmm9
	mulsd	%xmm8, %xmm9
	movsd	%xmm9, 96(%rsp)			/* FL[2] */
	movsd	24(%r14), %xmm9
	mulsd	%xmm8, %xmm9
	movsd	%xmm9, 104(%rsp)		/* FL[3] */
	movsd	32(%rsp), %xmm9
	addsd	%xmm2, %xmm9
	mulsd	%xmm1, %xmm9
	movsd	%xmm9, 112(%rsp)		/* FL[4] */

	/* ---- right state: UR -> 40..72, FR -> 120..152 ---- */
	movsd	%xmm3, 40(%rsp)			/* UR[0] = rR */
	movapd	%xmm3, %xmm8
	mulsd	%xmm4, %xmm8
	movsd	%xmm8, 48(%rsp)			/* UR[1] */
	movsd	16(%r13), %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, 56(%rsp)			/* UR[2] */
	movsd	24(%r13), %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, 64(%rsp)			/* UR[3] */
	movapd	%xmm4, %xmm11
	mulsd	%xmm4, %xmm11
	movsd	16(%r13), %xmm9
	mulsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm11
	movsd	24(%r13), %xmm9
	mulsd	%xmm9, %xmm9
	addsd	%xmm9, %xmm11			/* u2R */
	movapd	%xmm3, %xmm12
	mulsd	.Lhalf(%rip), %xmm12
	mulsd	%xmm11, %xmm12
	addsd	48(%r13), %xmm12
	movsd	%xmm12, 72(%rsp)		/* UR[4] */
	movapd	%xmm3, %xmm8
	mulsd	%xmm4, %xmm8			/* FR[0] = rR*uR */
	movsd	%xmm8, 120(%rsp)
	movapd	%xmm8, %xmm9
	mulsd	%xmm4, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, 128(%rsp)		/* FR[1] */
	movsd	16(%r13), %xmm9
	mulsd	%xmm8, %xmm9
	movsd	%xmm9, 136(%rsp)		/* FR[2] */
	movsd	24(%r13), %xmm9
	mulsd	%xmm8, %xmm9
	movsd	%xmm9, 144(%rsp)		/* FR[3] */
	movsd	72(%rsp), %xmm9
	addsd	%xmm5, %xmm9
	mulsd	%xmm4, %xmm9
	movsd	%xmm9, 152(%rsp)		/* FR[4] */

	/* ---- hybrid shock-branch ---- */
	cmpq	$0, 200(%rsp)
	je	.Lnonhyb
	cmpq	$0, (%r15)
	jne	.Lhyb
	cmpq	$0, 8(%r15)
	je	.Lnonhyb
.Lhyb:
	ucomisd	%xmm14, %xmm10		/* SL > 0 ? */
	ja	.Lcopy_FL
	ucomisd	%xmm13, %xmm14		/* 0 > SR ? */
	ja	.Lcopy_FR
	movapd	%xmm13, %xmm8
	mulsd	%xmm10, %xmm8		/* SR*SL */
	movapd	%xmm13, %xmm9
	subsd	%xmm10, %xmm9		/* SR-SL */

	movsd	80(%rsp), %xmm0
	mulsd	%xmm13, %xmm0
	movsd	120(%rsp), %xmm1
	mulsd	%xmm10, %xmm1
	subsd	%xmm1, %xmm0
	movsd	40(%rsp), %xmm2
	subsd	0(%rsp), %xmm2
	mulsd	%xmm8, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm9, %xmm0
	movsd	%xmm0, 0(%rbp)

	movsd	88(%rsp), %xmm0
	mulsd	%xmm13, %xmm0
	movsd	128(%rsp), %xmm1
	mulsd	%xmm10, %xmm1
	subsd	%xmm1, %xmm0
	movsd	48(%rsp), %xmm2
	subsd	8(%rsp), %xmm2
	mulsd	%xmm8, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm9, %xmm0
	movsd	%xmm0, 8(%rbp)

	movsd	96(%rsp), %xmm0
	mulsd	%xmm13, %xmm0
	movsd	136(%rsp), %xmm1
	mulsd	%xmm10, %xmm1
	subsd	%xmm1, %xmm0
	movsd	56(%rsp), %xmm2
	subsd	16(%rsp), %xmm2
	mulsd	%xmm8, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm9, %xmm0
	movsd	%xmm0, 16(%rbp)

	movsd	104(%rsp), %xmm0
	mulsd	%xmm13, %xmm0
	movsd	144(%rsp), %xmm1
	mulsd	%xmm10, %xmm1
	subsd	%xmm1, %xmm0
	movsd	64(%rsp), %xmm2
	subsd	24(%rsp), %xmm2
	mulsd	%xmm8, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm9, %xmm0
	movsd	%xmm0, 24(%rbp)

	movsd	112(%rsp), %xmm0
	mulsd	%xmm13, %xmm0
	movsd	152(%rsp), %xmm1
	mulsd	%xmm10, %xmm1
	subsd	%xmm1, %xmm0
	movsd	72(%rsp), %xmm2
	subsd	32(%rsp), %xmm2
	mulsd	%xmm8, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm9, %xmm0
	movsd	%xmm0, 32(%rbp)
	jmp	.Lnext

.Lnonhyb:
	ucomisd	%xmm14, %xmm10		/* SL >= 0 ? */
	jae	.Lcopy_FL

	/* sr_ur = SR-uR -> xmm8 ; sl_ul = SL-uL -> xmm9 */
	movapd	%xmm13, %xmm8
	subsd	%xmm4, %xmm8
	movapd	%xmm10, %xmm9
	subsd	%xmm1, %xmm9

	/* numerator = rR*uR*(SR-uR) - rL*uL*(SL-uL) + pL - pR -> xmm11 */
	movapd	%xmm3, %xmm11
	mulsd	%xmm4, %xmm11
	mulsd	%xmm8, %xmm11
	movapd	%xmm0, %xmm12
	mulsd	%xmm1, %xmm12
	mulsd	%xmm9, %xmm12
	subsd	%xmm12, %xmm11
	addsd	%xmm2, %xmm11
	subsd	%xmm5, %xmm11

	/* denominator = rR*(SR-uR) - rL*(SL-uL) -> xmm12 */
	movapd	%xmm3, %xmm12
	mulsd	%xmm8, %xmm12
	movapd	%xmm0, %xmm7
	mulsd	%xmm9, %xmm7
	subsd	%xmm7, %xmm12

	divsd	%xmm12, %xmm11		/* qs -> xmm11 */

	/* dL = SL-qs -> xmm6 ; dR = SR-qs -> xmm7 */
	movapd	%xmm10, %xmm6
	subsd	%xmm11, %xmm6
	movapd	%xmm13, %xmm7
	subsd	%xmm11, %xmm7

	/* ps = rL*nL*(qs-uL) + pL -> xmm15 */
	movapd	%xmm11, %xmm12
	subsd	%xmm1, %xmm12
	movapd	%xmm0, %xmm15
	mulsd	%xmm9, %xmm15
	mulsd	%xmm12, %xmm15
	addsd	%xmm2, %xmm15

	ucomisd	%xmm14, %xmm11		/* qs >= 0 ? */
	jb	1f
	/* left: S=SL, n=nL, d=dL, pU=pL, uU=uL, U=UL(0), FF=FL(80) */
	movapd	%xmm2, %xmm3
	movapd	%xmm1, %xmm4
	movapd	%xmm9, %xmm1
	movapd	%xmm6, %xmm2
	movapd	%xmm10, %xmm0
	xorl	%r10d, %r10d
	movl	$80, %r11d
	jmp	2f
1:
	ucomisd	%xmm14, %xmm13		/* SR >= 0 ? */
	jb	.Lcopy_FR
	/* right: S=SR, n=nR, d=dR, pU=pR, uU=uR, U=UR(40), FF=FR(120) */
	movapd	%xmm5, %xmm3
	movapd	%xmm8, %xmm1
	movapd	%xmm7, %xmm2
	movapd	%xmm13, %xmm0
	movl	$40, %r10d
	movl	$120, %r11d
2:
	/* US[0] = U0*n/d */
	movsd	(%rsp,%r10,1), %xmm5
	mulsd	%xmm1, %xmm5
	divsd	%xmm2, %xmm5
	movsd	%xmm5, 160(%rsp)
	/* US[1] = US0*qs */
	movapd	%xmm5, %xmm6
	mulsd	%xmm11, %xmm6
	movsd	%xmm6, 168(%rsp)
	/* US[2] */
	movsd	16(%rsp,%r10,1), %xmm6
	mulsd	%xmm1, %xmm6
	divsd	%xmm2, %xmm6
	movsd	%xmm6, 176(%rsp)
	/* US[3] */
	movsd	24(%rsp,%r10,1), %xmm6
	mulsd	%xmm1, %xmm6
	divsd	%xmm2, %xmm6
	movsd	%xmm6, 184(%rsp)
	/* US[4] = U4*n/d + (ps*qs - pU*uU)/d */
	movsd	32(%rsp,%r10,1), %xmm6
	mulsd	%xmm1, %xmm6
	divsd	%xmm2, %xmm6
	movapd	%xmm15, %xmm7
	mulsd	%xmm11, %xmm7
	movapd	%xmm3, %xmm8
	mulsd	%xmm4, %xmm8
	subsd	%xmm8, %xmm7
	divsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, 192(%rsp)

	/* F[v] = FF[v] + S*(US[v]-U[v]) */
	movsd	160(%rsp), %xmm5
	subsd	0(%rsp,%r10,1), %xmm5
	mulsd	%xmm0, %xmm5
	movsd	0(%rsp,%r11,1), %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, 0(%rbp)

	movsd	168(%rsp), %xmm5
	subsd	8(%rsp,%r10,1), %xmm5
	mulsd	%xmm0, %xmm5
	movsd	8(%rsp,%r11,1), %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, 8(%rbp)

	movsd	176(%rsp), %xmm5
	subsd	16(%rsp,%r10,1), %xmm5
	mulsd	%xmm0, %xmm5
	movsd	16(%rsp,%r11,1), %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, 16(%rbp)

	movsd	184(%rsp), %xmm5
	subsd	24(%rsp,%r10,1), %xmm5
	mulsd	%xmm0, %xmm5
	movsd	24(%rsp,%r11,1), %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, 24(%rbp)

	movsd	192(%rsp), %xmm5
	subsd	32(%rsp,%r10,1), %xmm5
	mulsd	%xmm0, %xmm5
	movsd	32(%rsp,%r11,1), %xmm6
	addsd	%xmm5, %xmm6
	movsd	%xmm6, 32(%rbp)
	jmp	.Lnext

	/* ---- copy / zero outputs ---- */
.Lcopy_FL:
	movsd	80(%rsp), %xmm0
	movsd	%xmm0, 0(%rbp)
	movsd	88(%rsp), %xmm0
	movsd	%xmm0, 8(%rbp)
	movsd	96(%rsp), %xmm0
	movsd	%xmm0, 16(%rbp)
	movsd	104(%rsp), %xmm0
	movsd	%xmm0, 24(%rbp)
	movsd	112(%rsp), %xmm0
	movsd	%xmm0, 32(%rbp)
	jmp	.Lnext

.Lcopy_FR:
	movsd	120(%rsp), %xmm0
	movsd	%xmm0, 0(%rbp)
	movsd	128(%rsp), %xmm0
	movsd	%xmm0, 8(%rbp)
	movsd	136(%rsp), %xmm0
	movsd	%xmm0, 16(%rbp)
	movsd	144(%rsp), %xmm0
	movsd	%xmm0, 24(%rbp)
	movsd	152(%rsp), %xmm0
	movsd	%xmm0, 32(%rbp)
	jmp	.Lnext

.Lzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%rbp)
	movsd	%xmm0, 8(%rbp)
	movsd	%xmm0, 16(%rbp)
	movsd	%xmm0, 24(%rbp)
	movsd	%xmm0, 32(%rbp)
	jmp	.Lnext

.Lnext:
	addq	$56, %r14
	addq	$56, %r13
	addq	$40, %rbp
	addq	$8, %r15
	incq	%rbx
	jmp	.Lloop

.Ldone:
	addq	$216, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	spark_riemann, .-spark_riemann

	.section	.note.GNU-stack,"",@progbits
