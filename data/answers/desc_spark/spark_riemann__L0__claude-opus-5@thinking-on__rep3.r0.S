/* spark_riemann: HLLC / hybrid-HLLE Riemann solver, x86-64 SysV, SSE2 */

	.section	.rodata
	.align	8
.LChalf:
	.quad	0x3fe0000000000000		/* 0.5 */

	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

/* ---- helper macros ---------------------------------------------------- */

/* copy 5 doubles from stack slot \base to flux (%r9) */
.macro	COPY5 base
	movupd	\base+0(%rsp), %xmm0
	movupd	%xmm0, 0(%r9)
	movupd	\base+16(%rsp), %xmm0
	movupd	%xmm0, 16(%r9)
	movsd	\base+32(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
.endm

/* one component of the HLL average, offset \o (xmm12=SR, xmm13=SL,
   xmm4=SR*SL, xmm5=SR-SL) */
.macro	HLLV o
	movsd	80+\o(%rsp), %xmm0		/* FL[v] */
	mulsd	%xmm12, %xmm0			/* SR*FL[v] */
	movsd	120+\o(%rsp), %xmm1		/* FR[v] */
	mulsd	%xmm13, %xmm1			/* SL*FR[v] */
	subsd	%xmm1, %xmm0
	movsd	40+\o(%rsp), %xmm1		/* UR[v] */
	subsd	0+\o(%rsp), %xmm1		/* UR[v]-UL[v] */
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm5, %xmm0
	movsd	%xmm0, \o(%r9)
.endm

/* F[v] = FF[v] + S*(US[v]-U[v]) ; %rax = U base, %r11 = FF base,
   US at 160(%rsp), S in xmm11 */
.macro	FINALV o
	movsd	160+\o(%rsp), %xmm0
	subsd	\o(%rax), %xmm0
	mulsd	%xmm11, %xmm0
	addsd	\o(%r11), %xmm0
	movsd	%xmm0, \o(%r9)
.endm

/* ---------------------------------------------------------------------- *
 *  rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *  xmm0 = tiny, r9 = flux
 *
 *  stack frame (264 bytes, 16-byte aligned):
 *     0..32   UL[0..4]
 *    40..72   UR[0..4]
 *    80..112  FL[0..4]
 *   120..152  FR[0..4]
 *   160..192  US[0..4]
 * ---------------------------------------------------------------------- */
spark_riemann:
	subq	$264, %rsp
	leaq	1(%rdi), %r10			/* iteration count = n+1 */
	addq	$56, %rsi			/* R = qm + 7*(f+1), f=0 */
	movapd	%xmm0, %xmm15			/* tiny */
	xorpd	%xmm14, %xmm14			/* 0.0 */

.Lloop:
	/* ---- load primary state ---- */
	movsd	0(%rdx), %xmm11			/* rL */
	movsd	8(%rdx), %xmm10			/* uL */
	movsd	32(%rdx), %xmm9			/* pL */
	movsd	0(%rsi), %xmm8			/* rR */
	movsd	8(%rsi), %xmm7			/* uR */
	movsd	32(%rsi), %xmm6			/* pR */

	/* ---- tiny-state bail-out ---- */
	comisd	%xmm15, %xmm11
	jae	1f
	comisd	%xmm14, %xmm11
	ja	.Lzero
1:
	comisd	%xmm15, %xmm8
	jae	2f
	comisd	%xmm14, %xmm8
	ja	.Lzero
2:
	comisd	%xmm15, %xmm9
	jae	3f
	comisd	%xmm14, %xmm9
	ja	.Lzero
3:
	comisd	%xmm15, %xmm6
	jae	4f
	comisd	%xmm14, %xmm6
	ja	.Lzero
4:
	/* ---- sound speeds and signal speeds ---- */
	movsd	40(%rdx), %xmm0
	mulsd	%xmm9, %xmm0
	divsd	%xmm11, %xmm0
	sqrtsd	%xmm0, %xmm0			/* cL */
	movsd	40(%rsi), %xmm1
	mulsd	%xmm6, %xmm1
	divsd	%xmm8, %xmm1
	sqrtsd	%xmm1, %xmm1			/* cR */

	movapd	%xmm10, %xmm13
	subsd	%xmm0, %xmm13			/* uL-cL */
	movapd	%xmm7, %xmm2
	subsd	%xmm1, %xmm2			/* uR-cR */
	minsd	%xmm2, %xmm13			/* SL */

	movapd	%xmm10, %xmm12
	addsd	%xmm0, %xmm12			/* uL+cL */
	movapd	%xmm7, %xmm2
	addsd	%xmm1, %xmm2			/* uR+cR */
	maxsd	%xmm2, %xmm12			/* SR */

	/* ---- left conserved state / flux ---- */
	movsd	%xmm11, 0(%rsp)			/* UL[0] = rL */
	movapd	%xmm11, %xmm0
	mulsd	%xmm10, %xmm0			/* rL*uL */
	movsd	%xmm0, 8(%rsp)			/* UL[1] */
	movsd	%xmm0, 80(%rsp)			/* FL[0] */
	movsd	16(%rdx), %xmm1			/* vyL */
	movsd	24(%rdx), %xmm2			/* vzL */
	movapd	%xmm1, %xmm3
	mulsd	%xmm11, %xmm3
	movsd	%xmm3, 16(%rsp)			/* UL[2] */
	movapd	%xmm2, %xmm3
	mulsd	%xmm11, %xmm3
	movsd	%xmm3, 24(%rsp)			/* UL[3] */
	movapd	%xmm0, %xmm3
	mulsd	%xmm1, %xmm3
	movsd	%xmm3, 96(%rsp)			/* FL[2] */
	movapd	%xmm0, %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, 104(%rsp)		/* FL[3] */
	movapd	%xmm0, %xmm3
	mulsd	%xmm10, %xmm3
	addsd	%xmm9, %xmm3
	movsd	%xmm3, 88(%rsp)			/* FL[1] */
	mulsd	%xmm1, %xmm1
	mulsd	%xmm2, %xmm2
	movapd	%xmm10, %xmm3
	mulsd	%xmm10, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3			/* u2L */
	movsd	.LChalf(%rip), %xmm4
	mulsd	%xmm11, %xmm4
	mulsd	%xmm3, %xmm4
	addsd	48(%rdx), %xmm4
	movsd	%xmm4, 32(%rsp)			/* UL[4] */
	addsd	%xmm9, %xmm4
	mulsd	%xmm10, %xmm4
	movsd	%xmm4, 112(%rsp)		/* FL[4] */

	/* ---- right conserved state / flux ---- */
	movsd	%xmm8, 40(%rsp)			/* UR[0] = rR */
	movapd	%xmm8, %xmm0
	mulsd	%xmm7, %xmm0			/* rR*uR */
	movsd	%xmm0, 48(%rsp)			/* UR[1] */
	movsd	%xmm0, 120(%rsp)		/* FR[0] */
	movsd	16(%rsi), %xmm1			/* vyR */
	movsd	24(%rsi), %xmm2			/* vzR */
	movapd	%xmm1, %xmm3
	mulsd	%xmm8, %xmm3
	movsd	%xmm3, 56(%rsp)			/* UR[2] */
	movapd	%xmm2, %xmm3
	mulsd	%xmm8, %xmm3
	movsd	%xmm3, 64(%rsp)			/* UR[3] */
	movapd	%xmm0, %xmm3
	mulsd	%xmm1, %xmm3
	movsd	%xmm3, 136(%rsp)		/* FR[2] */
	movapd	%xmm0, %xmm3
	mulsd	%xmm2, %xmm3
	movsd	%xmm3, 144(%rsp)		/* FR[3] */
	movapd	%xmm0, %xmm3
	mulsd	%xmm7, %xmm3
	addsd	%xmm6, %xmm3
	movsd	%xmm3, 128(%rsp)		/* FR[1] */
	mulsd	%xmm1, %xmm1
	mulsd	%xmm2, %xmm2
	movapd	%xmm7, %xmm3
	mulsd	%xmm7, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3			/* u2R */
	movsd	.LChalf(%rip), %xmm4
	mulsd	%xmm8, %xmm4
	mulsd	%xmm3, %xmm4
	addsd	48(%rsi), %xmm4
	movsd	%xmm4, 72(%rsp)			/* UR[4] */
	addsd	%xmm6, %xmm4
	mulsd	%xmm7, %xmm4
	movsd	%xmm4, 152(%rsp)		/* FR[4] */

	/* ---- hybrid (HLL) branch ---- */
	testq	%r8, %r8
	je	.Lnohyb
	cmpq	$0, (%rcx)
	jne	.Lhyb
	cmpq	$0, 8(%rcx)
	je	.Lnohyb
.Lhyb:
	comisd	%xmm14, %xmm13			/* SL > 0 ? */
	ja	.LcopyFL
	comisd	%xmm14, %xmm12			/* SR < 0 ? */
	jb	.LcopyFR
	movapd	%xmm12, %xmm5
	subsd	%xmm13, %xmm5			/* SR-SL */
	movapd	%xmm12, %xmm4
	mulsd	%xmm13, %xmm4			/* SR*SL */
	HLLV	0
	HLLV	8
	HLLV	16
	HLLV	24
	HLLV	32
	jmp	.Lnextiter

	/* ---- HLLC branch ---- */
.Lnohyb:
	comisd	%xmm14, %xmm13			/* SL >= 0 ? */
	jae	.LcopyFL

	movapd	%xmm12, %xmm1
	subsd	%xmm7, %xmm1			/* nR = SR-uR */
	movapd	%xmm13, %xmm2
	subsd	%xmm10, %xmm2			/* nL = SL-uL */

	movapd	%xmm8, %xmm3
	mulsd	%xmm7, %xmm3
	mulsd	%xmm1, %xmm3			/* rR*uR*(SR-uR) */
	movapd	%xmm11, %xmm4
	mulsd	%xmm10, %xmm4
	mulsd	%xmm2, %xmm4			/* rL*uL*(SL-uL) */
	subsd	%xmm4, %xmm3
	addsd	%xmm9, %xmm3
	subsd	%xmm6, %xmm3			/* numerator */
	movapd	%xmm8, %xmm4
	mulsd	%xmm1, %xmm4			/* rR*(SR-uR) */
	movapd	%xmm11, %xmm5
	mulsd	%xmm2, %xmm5			/* rL*(SL-uL) */
	subsd	%xmm5, %xmm4			/* denominator */
	divsd	%xmm4, %xmm3			/* qs */

	movapd	%xmm3, %xmm4
	subsd	%xmm10, %xmm4			/* qs-uL */
	movapd	%xmm11, %xmm5
	mulsd	%xmm2, %xmm5			/* rL*nL */
	mulsd	%xmm4, %xmm5
	addsd	%xmm9, %xmm5			/* ps */

	comisd	%xmm14, %xmm3			/* qs >= 0 ? */
	jae	.Lstarleft
	comisd	%xmm14, %xmm12			/* SR >= 0 ? */
	jb	.LcopyFR

	/* right star state */
	movapd	%xmm1, %xmm2			/* n = nR */
	movapd	%xmm12, %xmm11			/* S = SR */
	movapd	%xmm6, %xmm8			/* p = pR */
						/* u = uR already in xmm7 */
	leaq	40(%rsp), %rax			/* U = UR */
	leaq	120(%rsp), %r11			/* FF = FR */
	jmp	.Lstarcommon

.Lstarleft:
	movapd	%xmm13, %xmm11			/* S = SL */
	movapd	%xmm9, %xmm8			/* p = pL */
	movapd	%xmm10, %xmm7			/* u = uL */
						/* n = nL already in xmm2 */
	leaq	0(%rsp), %rax			/* U = UL */
	leaq	80(%rsp), %r11			/* FF = FL */

.Lstarcommon:
	movapd	%xmm11, %xmm0
	subsd	%xmm3, %xmm0			/* d = S - qs */
	movsd	0(%rax), %xmm1
	mulsd	%xmm2, %xmm1
	divsd	%xmm0, %xmm1			/* US[0] */
	movsd	%xmm1, 160(%rsp)
	mulsd	%xmm3, %xmm1
	movsd	%xmm1, 168(%rsp)		/* US[1] = US[0]*qs */
	movsd	16(%rax), %xmm1
	mulsd	%xmm2, %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, 176(%rsp)		/* US[2] */
	movsd	24(%rax), %xmm1
	mulsd	%xmm2, %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, 184(%rsp)		/* US[3] */
	movsd	32(%rax), %xmm1
	mulsd	%xmm2, %xmm1
	divsd	%xmm0, %xmm1			/* U[4]*n/d */
	mulsd	%xmm3, %xmm5			/* ps*qs */
	movapd	%xmm8, %xmm4
	mulsd	%xmm7, %xmm4			/* p*u */
	subsd	%xmm4, %xmm5
	divsd	%xmm0, %xmm5
	addsd	%xmm5, %xmm1
	movsd	%xmm1, 192(%rsp)		/* US[4] */

	FINALV	0
	FINALV	8
	FINALV	16
	FINALV	24
	FINALV	32
	jmp	.Lnextiter

.LcopyFL:
	COPY5	80
	jmp	.Lnextiter

.LcopyFR:
	COPY5	120
	jmp	.Lnextiter

.Lzero:
	xorpd	%xmm0, %xmm0
	movupd	%xmm0, 0(%r9)
	movupd	%xmm0, 16(%r9)
	movsd	%xmm0, 32(%r9)

.Lnextiter:
	addq	$56, %rdx			/* L += 7 doubles */
	addq	$56, %rsi			/* R += 7 doubles */
	addq	$40, %r9			/* F += 5 doubles */
	addq	$8, %rcx			/* shock++ */
	decq	%r10
	jne	.Lloop

	addq	$264, %rsp
	ret
	.size	spark_riemann, .-spark_riemann
	.section	.note.GNU-stack,"",@progbits
