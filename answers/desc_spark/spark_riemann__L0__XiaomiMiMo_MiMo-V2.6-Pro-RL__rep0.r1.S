/*  spark_riemann(n, qm, qp, shock, hybrid, tiny, flux)

    System V AMD64 ABI
        rdi = n            rsi = qm
        rdx = qp           rcx = shock
        r8  = hybrid       xmm0 = tiny
        r9  = flux

    Face f (0 <= f <= n):  L = qp + 56*f  (rsi),  R = qm + 56*(f+1) (rdx).

    Stack frame (384 bytes):
         0   UL[5]          40   UR[5]
        80   FL[5]         120   FR[5]
       160   US[5]
       200 rL 208 uLx 216 uLy 224 uLz 232 pL 240 gL 248 eL
       256 rR 264 uRx 272 uRy 280 uRz 288 pR 296 gR 304 eR
       312 SL 320 SR  328 nL  336 nR  344 qs  352 ps  360 S
*/

	.section	.rodata
	.p2align	3
.Lhalf:
	.double	0.5

	.text
	.p2align	4
	.globl	spark_riemann
	.type	spark_riemann, @function
spark_riemann:
	subq	$384, %rsp

	/* rdi = flux + 40*(n+1) : one past the last face */
	movq	%rdi, %rax
	addq	$1, %rax
	imulq	$40, %rax
	addq	%r9, %rax
	movq	%rax, %rdi

	/* at f = 0:  rsi = L = qp,  rdx = R = qm + 56,  rcx = &shock[0] */
	addq	$56, %rdx

	jmp	.Ltest

	.p2align	4
.Lface:
	/* ---------------- load the two face states ---------------- */
	movsd	0(%rsi), %xmm1			/* rL  */
	movsd	8(%rsi), %xmm2			/* uLx */
	movsd	16(%rsi), %xmm3			/* uLy */
	movsd	24(%rsi), %xmm4			/* uLz */
	movsd	32(%rsi), %xmm5			/* pL  */
	movsd	40(%rsi), %xmm6			/* gL  */
	movsd	48(%rsi), %xmm7			/* eL  */
	movsd	%xmm1, 200(%rsp)
	movsd	%xmm2, 208(%rsp)
	movsd	%xmm3, 216(%rsp)
	movsd	%xmm4, 224(%rsp)
	movsd	%xmm5, 232(%rsp)
	movsd	%xmm6, 240(%rsp)
	movsd	%xmm7, 248(%rsp)

	movsd	0(%rdx), %xmm8			/* rR  */
	movsd	8(%rdx), %xmm9			/* uRx */
	movsd	16(%rdx), %xmm10		/* uRy */
	movsd	24(%rdx), %xmm11		/* uRz */
	movsd	32(%rdx), %xmm12		/* pR  */
	movsd	40(%rdx), %xmm13		/* gR  */
	movsd	48(%rdx), %xmm14		/* eR  */
	movsd	%xmm8, 256(%rsp)
	movsd	%xmm9, 264(%rsp)
	movsd	%xmm10, 272(%rsp)
	movsd	%xmm11, 280(%rsp)
	movsd	%xmm12, 288(%rsp)
	movsd	%xmm13, 296(%rsp)
	movsd	%xmm14, 304(%rsp)

	/* ---------------- tiny / vacuum check ---------------- */
	xorpd	%xmm15, %xmm15
	ucomisd	%xmm15, %xmm1			/* rL ? 0 */
	jbe	.Lchk_rR			/* !(rL > 0) */
	ucomisd	%xmm0, %xmm1			/* rL ? tiny */
	jb	.Lzero_flux
.Lchk_rR:
	ucomisd	%xmm15, %xmm8			/* rR ? 0 */
	jbe	.Lchk_pL
	ucomisd	%xmm0, %xmm8
	jb	.Lzero_flux
.Lchk_pL:
	ucomisd	%xmm15, %xmm5			/* pL ? 0 */
	jbe	.Lchk_pR
	ucomisd	%xmm0, %xmm5
	jb	.Lzero_flux
.Lchk_pR:
	ucomisd	%xmm15, %xmm12			/* pR ? 0 */
	jbe	.Lnoheavy
	ucomisd	%xmm0, %xmm12
	jb	.Lzero_flux
.Lnoheavy:

	/* ---------------- wave speeds ---------------- */
	/* cL = sqrt(gL*pL/rL) */
	movsd	240(%rsp), %xmm1
	mulsd	232(%rsp), %xmm1
	divsd	200(%rsp), %xmm1
	sqrtsd	%xmm1, %xmm1
	/* cR = sqrt(gR*pR/rR) */
	movsd	296(%rsp), %xmm2
	mulsd	288(%rsp), %xmm2
	divsd	256(%rsp), %xmm2
	sqrtsd	%xmm2, %xmm2

	/* SL = min(uL-cL, uR-cR) */
	movsd	208(%rsp), %xmm3
	subsd	%xmm1, %xmm3			/* uL - cL */
	movsd	264(%rsp), %xmm4
	subsd	%xmm2, %xmm4			/* uR - cR */
	movapd	%xmm3, %xmm5
	minsd	%xmm4, %xmm5
	movsd	%xmm5, 312(%rsp)		/* SL */

	/* SR = max(uL+cL, uR+cR) */
	movsd	208(%rsp), %xmm3
	addsd	%xmm1, %xmm3			/* uL + cL */
	movsd	264(%rsp), %xmm4
	addsd	%xmm2, %xmm4			/* uR + cR */
	movapd	%xmm3, %xmm5
	maxsd	%xmm4, %xmm5
	movsd	%xmm5, 320(%rsp)		/* SR */

	/* ---------------- U_L and F_L ---------------- */
	movsd	208(%rsp), %xmm1
	mulsd	%xmm1, %xmm1			/* uLx^2 */
	movsd	216(%rsp), %xmm2
	mulsd	%xmm2, %xmm2			/* uLy^2 */
	addsd	%xmm2, %xmm1
	movsd	224(%rsp), %xmm3
	mulsd	%xmm3, %xmm3			/* uLz^2 */
	addsd	%xmm3, %xmm1			/* u2L */

	movsd	.Lhalf(%rip), %xmm2
	mulsd	200(%rsp), %xmm2		/* 0.5*rL */
	mulsd	%xmm1, %xmm2			/* 0.5*rL*u2L */
	addsd	248(%rsp), %xmm2		/* + eL */
	movsd	%xmm2, 32(%rsp)			/* UL[4] */

	movsd	200(%rsp), %xmm1		/* rL */
	movsd	%xmm1, 0(%rsp)			/* UL[0] */
	movsd	208(%rsp), %xmm2
	mulsd	%xmm1, %xmm2			/* rL*uLx */
	movsd	%xmm2, 8(%rsp)			/* UL[1] */
	movsd	216(%rsp), %xmm3
	mulsd	%xmm1, %xmm3
	movsd	%xmm3, 16(%rsp)			/* UL[2] */
	movsd	224(%rsp), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm4, 24(%rsp)			/* UL[3] */

	movsd	%xmm2, 80(%rsp)			/* FL[0] */
	movsd	208(%rsp), %xmm5
	mulsd	%xmm2, %xmm5			/* FL[0]*uLx */
	addsd	232(%rsp), %xmm5		/* + pL */
	movsd	%xmm5, 88(%rsp)			/* FL[1] */
	movsd	216(%rsp), %xmm5
	mulsd	%xmm2, %xmm5
	movsd	%xmm5, 96(%rsp)			/* FL[2] */
	movsd	224(%rsp), %xmm5
	mulsd	%xmm2, %xmm5
	movsd	%xmm5, 104(%rsp)		/* FL[3] */
	movsd	32(%rsp), %xmm5			/* UL[4] */
	addsd	232(%rsp), %xmm5		/* + pL */
	mulsd	208(%rsp), %xmm5		/* * uLx */
	movsd	%xmm5, 112(%rsp)		/* FL[4] */

	/* ---------------- U_R and F_R ---------------- */
	movsd	264(%rsp), %xmm1
	mulsd	%xmm1, %xmm1			/* uRx^2 */
	movsd	272(%rsp), %xmm2
	mulsd	%xmm2, %xmm2			/* uRy^2 */
	addsd	%xmm2, %xmm1
	movsd	280(%rsp), %xmm3
	mulsd	%xmm3, %xmm3			/* uRz^2 */
	addsd	%xmm3, %xmm1			/* u2R */

	movsd	.Lhalf(%rip), %xmm2
	mulsd	256(%rsp), %xmm2		/* 0.5*rR */
	mulsd	%xmm1, %xmm2			/* 0.5*rR*u2R */
	addsd	304(%rsp), %xmm2		/* + eR */
	movsd	%xmm2, 72(%rsp)			/* UR[4] */

	movsd	256(%rsp), %xmm1		/* rR */
	movsd	%xmm1, 40(%rsp)			/* UR[0] */
	movsd	264(%rsp), %xmm2
	mulsd	%xmm1, %xmm2			/* rR*uRx */
	movsd	%xmm2, 48(%rsp)			/* UR[1] */
	movsd	272(%rsp), %xmm3
	mulsd	%xmm1, %xmm3
	movsd	%xmm3, 56(%rsp)			/* UR[2] */
	movsd	280(%rsp), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm4, 64(%rsp)			/* UR[3] */

	movsd	%xmm2, 120(%rsp)		/* FR[0] */
	movsd	264(%rsp), %xmm5
	mulsd	%xmm2, %xmm5			/* FR[0]*uRx */
	addsd	288(%rsp), %xmm5		/* + pR */
	movsd	%xmm5, 128(%rsp)		/* FR[1] */
	movsd	272(%rsp), %xmm5
	mulsd	%xmm2, %xmm5
	movsd	%xmm5, 136(%rsp)		/* FR[2] */
	movsd	280(%rsp), %xmm5
	mulsd	%xmm2, %xmm5
	movsd	%xmm5, 144(%rsp)		/* FR[3] */
	movsd	72(%rsp), %xmm5			/* UR[4] */
	addsd	288(%rsp), %xmm5		/* + pR */
	mulsd	264(%rsp), %xmm5		/* * uRx */
	movsd	%xmm5, 152(%rsp)		/* FR[4] */

	/* ---------------- dispatch ---------------- */
	testq	%r8, %r8
	je	.Lstd
	movq	(%rcx), %rax
	orq	8(%rcx), %rax
	je	.Lstd

	/* hybrid + shock[f] or shock[f+1] */
	xorpd	%xmm15, %xmm15
	movsd	312(%rsp), %xmm1		/* SL */
	ucomisd	%xmm15, %xmm1			/* SL ? 0 */
	ja	.LcopyFL			/* SL > 0 */
	movsd	320(%rsp), %xmm2		/* SR */
	ucomisd	%xmm15, %xmm2			/* SR ? 0 */
	jb	.LcopyFR			/* SR < 0 */

	/* F[v] = (SR*FL[v] - SL*FR[v] + SR*SL*(UR[v]-UL[v])) / (SR-SL) */
	movsd	320(%rsp), %xmm3		/* SR */
	movsd	312(%rsp), %xmm4		/* SL */
	movapd	%xmm3, %xmm5
	mulsd	%xmm4, %xmm5			/* SR*SL */
	movapd	%xmm3, %xmm6
	subsd	%xmm4, %xmm6			/* SR-SL */
	xorl	%eax, %eax
.Lhloop:
	movsd	80(%rsp,%rax,8), %xmm7		/* FL[v] */
	mulsd	%xmm3, %xmm7			/* SR*FL[v] */
	movsd	120(%rsp,%rax,8), %xmm8		/* FR[v] */
	mulsd	%xmm4, %xmm8			/* SL*FR[v] */
	subsd	%xmm8, %xmm7
	movsd	40(%rsp,%rax,8), %xmm9		/* UR[v] */
	subsd	(%rsp,%rax,8), %xmm9		/* UR[v]-UL[v] */
	mulsd	%xmm5, %xmm9
	addsd	%xmm9, %xmm7
	divsd	%xmm6, %xmm7
	movsd	%xmm7, (%r9,%rax,8)
	addq	$1, %rax
	cmpq	$5, %rax
	jne	.Lhloop
	jmp	.Ladvance

	/* ---------------- standard path ---------------- */
.Lstd:
	xorpd	%xmm15, %xmm15
	movsd	312(%rsp), %xmm1		/* SL */
	ucomisd	%xmm15, %xmm1			/* SL ? 0 */
	jae	.LcopyFL			/* SL >= 0 */

	/* nL = SL-uL, nR = SR-uR */
	movsd	312(%rsp), %xmm1
	subsd	208(%rsp), %xmm1		/* nL */
	movsd	%xmm1, 328(%rsp)
	movsd	320(%rsp), %xmm2
	subsd	264(%rsp), %xmm2		/* nR */
	movsd	%xmm2, 336(%rsp)

	/* numerator */
	movsd	256(%rsp), %xmm3
	mulsd	264(%rsp), %xmm3		/* rR*uR */
	mulsd	%xmm2, %xmm3			/* rR*uR*(SR-uR) */
	movsd	200(%rsp), %xmm4
	mulsd	208(%rsp), %xmm4		/* rL*uL */
	mulsd	%xmm1, %xmm4			/* rL*uL*(SL-uL) */
	subsd	%xmm4, %xmm3
	addsd	232(%rsp), %xmm3		/* + pL */
	subsd	288(%rsp), %xmm3		/* - pR */

	/* denominator */
	movsd	256(%rsp), %xmm5
	mulsd	%xmm2, %xmm5			/* rR*(SR-uR) */
	movsd	200(%rsp), %xmm6
	mulsd	%xmm1, %xmm6			/* rL*(SL-uL) */
	subsd	%xmm6, %xmm5

	divsd	%xmm5, %xmm3			/* qs */
	movsd	%xmm3, 344(%rsp)

	/* ps = rL*nL*(qs-uL) + pL */
	movsd	200(%rsp), %xmm4
	mulsd	%xmm1, %xmm4			/* rL*nL */
	movsd	%xmm3, %xmm2			/* qs */
	subsd	208(%rsp), %xmm2		/* qs-uL */
	mulsd	%xmm2, %xmm4
	addsd	232(%rsp), %xmm4		/* + pL */
	movsd	%xmm4, 352(%rsp)		/* ps */

	xorpd	%xmm15, %xmm15
	ucomisd	%xmm15, %xmm3			/* qs ? 0 */
	jae	.LstarL
	movsd	320(%rsp), %xmm5		/* SR */
	ucomisd	%xmm15, %xmm5			/* SR ? 0 */
	jae	.LstarR
	jmp	.LcopyFR

	/* ----- left star region ----- */
.LstarL:
	movsd	312(%rsp), %xmm10		/* S = SL */
	movsd	%xmm10, 360(%rsp)
	movsd	328(%rsp), %xmm11		/* nL */
	movapd	%xmm10, %xmm12
	subsd	344(%rsp), %xmm12		/* dL = SL - qs */

	movsd	0(%rsp), %xmm1			/* UL[0] */
	mulsd	%xmm11, %xmm1
	divsd	%xmm12, %xmm1
	movsd	%xmm1, 160(%rsp)		/* US[0] */
	movapd	%xmm1, %xmm2
	mulsd	344(%rsp), %xmm2		/* US[0]*qs */
	movsd	%xmm2, 168(%rsp)		/* US[1] */
	movsd	16(%rsp), %xmm3			/* UL[2] */
	mulsd	%xmm11, %xmm3
	divsd	%xmm12, %xmm3
	movsd	%xmm3, 176(%rsp)		/* US[2] */
	movsd	24(%rsp), %xmm4			/* UL[3] */
	mulsd	%xmm11, %xmm4
	divsd	%xmm12, %xmm4
	movsd	%xmm4, 184(%rsp)		/* US[3] */
	movsd	32(%rsp), %xmm5			/* UL[4] */
	mulsd	%xmm11, %xmm5
	divsd	%xmm12, %xmm5
	movsd	352(%rsp), %xmm6		/* ps */
	mulsd	344(%rsp), %xmm6		/* ps*qs */
	movsd	232(%rsp), %xmm7		/* pL */
	mulsd	208(%rsp), %xmm7		/* pL*uL */
	subsd	%xmm7, %xmm6
	divsd	%xmm12, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 192(%rsp)		/* US[4] */

	leaq	(%rsp), %r10			/* U = UL */
	leaq	80(%rsp), %r11			/* FF = FL */
	jmp	.Lcombine

	/* ----- right star region ----- */
.LstarR:
	movsd	320(%rsp), %xmm10		/* S = SR */
	movsd	%xmm10, 360(%rsp)
	movsd	336(%rsp), %xmm11		/* nR */
	movapd	%xmm10, %xmm12
	subsd	344(%rsp), %xmm12		/* dR = SR - qs */

	movsd	40(%rsp), %xmm1			/* UR[0] */
	mulsd	%xmm11, %xmm1
	divsd	%xmm12, %xmm1
	movsd	%xmm1, 160(%rsp)		/* US[0] */
	movapd	%xmm1, %xmm2
	mulsd	344(%rsp), %xmm2
	movsd	%xmm2, 168(%rsp)		/* US[1] */
	movsd	56(%rsp), %xmm3			/* UR[2] */
	mulsd	%xmm11, %xmm3
	divsd	%xmm12, %xmm3
	movsd	%xmm3, 176(%rsp)		/* US[2] */
	movsd	64(%rsp), %xmm4			/* UR[3] */
	mulsd	%xmm11, %xmm4
	divsd	%xmm12, %xmm4
	movsd	%xmm4, 184(%rsp)		/* US[3] */
	movsd	72(%rsp), %xmm5			/* UR[4] */
	mulsd	%xmm11, %xmm5
	divsd	%xmm12, %xmm5
	movsd	352(%rsp), %xmm6		/* ps */
	mulsd	344(%rsp), %xmm6		/* ps*qs */
	movsd	288(%rsp), %xmm7		/* pR */
	mulsd	264(%rsp), %xmm7		/* pR*uR */
	subsd	%xmm7, %xmm6
	divsd	%xmm12, %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 192(%rsp)		/* US[4] */

	leaq	40(%rsp), %r10			/* U = UR */
	leaq	120(%rsp), %r11			/* FF = FR */

	/* F[v] = FF[v] + S*(US[v] - U[v]) */
.Lcombine:
	movsd	360(%rsp), %xmm14		/* S */
	xorl	%eax, %eax
.Lcloop:
	movsd	160(%rsp,%rax,8), %xmm15
	subsd	(%r10,%rax,8), %xmm15		/* US[v] - U[v] */
	mulsd	%xmm14, %xmm15			/* S*(...) */
	addsd	(%r11,%rax,8), %xmm15		/* + FF[v] */
	movsd	%xmm15, (%r9,%rax,8)
	addq	$1, %rax
	cmpq	$5, %rax
	jne	.Lcloop
	jmp	.Ladvance

	/* ---------------- F = FL ---------------- */
.LcopyFL:
	movsd	80(%rsp), %xmm1
	movsd	%xmm1, 0(%r9)
	movsd	88(%rsp), %xmm1
	movsd	%xmm1, 8(%r9)
	movsd	96(%rsp), %xmm1
	movsd	%xmm1, 16(%r9)
	movsd	104(%rsp), %xmm1
	movsd	%xmm1, 24(%r9)
	movsd	112(%rsp), %xmm1
	movsd	%xmm1, 32(%r9)
	jmp	.Ladvance

	/* ---------------- F = FR ---------------- */
.LcopyFR:
	movsd	120(%rsp), %xmm1
	movsd	%xmm1, 0(%r9)
	movsd	128(%rsp), %xmm1
	movsd	%xmm1, 8(%r9)
	movsd	136(%rsp), %xmm1
	movsd	%xmm1, 16(%r9)
	movsd	144(%rsp), %xmm1
	movsd	%xmm1, 24(%r9)
	movsd	152(%rsp), %xmm1
	movsd	%xmm1, 32(%r9)
	jmp	.Ladvance

	/* ---------------- F = 0 ---------------- */
.Lzero_flux:
	xorpd	%xmm1, %xmm1
	movsd	%xmm1, 0(%r9)
	movsd	%xmm1, 8(%r9)
	movsd	%xmm1, 16(%r9)
	movsd	%xmm1, 24(%r9)
	movsd	%xmm1, 32(%r9)

.Ladvance:
	/* next face: f -> f+1 */
	addq	$56, %rsi			/* L */
	addq	$56, %rdx			/* R */
	addq	$8, %rcx			/* &shock[f] */
	addq	$40, %r9			/* F */

.Ltest:
	cmpq	%rdi, %r9
	jne	.Lface

	addq	$384, %rsp
	ret

	.size	spark_riemann, .-spark_riemann
	.section	.note.GNU-stack,"",@progbits
