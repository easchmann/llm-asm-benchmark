/* spark_faceflux: WENO-Z style reconstruction + HLL/HLLC Riemann solver
 * with viscosity, x86-64 SysV, GNU as (AT&T). No calls to other functions.
 *
 * Streaming design: cells -1..n are processed in order. Each cell's
 * flattening coefficient and left/right reconstructed states are computed
 * into small stack buffers; face f is then formed from the right state of
 * cell f-1 (kept in PREVR) and the left state of cell f (CURL).
 */

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

/* ---- stack frame layout (byte offsets from %rsp) ---- */
	.equ	TINY,      168
	.equ	SMALLDENS, 176
	.equ	SMALLPRES, 184
	.equ	CVISC,     192
	.equ	NARG,      200
	.equ	QARG,      208
	.equ	SHARG,     216
	.equ	HYB,       224
	.equ	FLARG,     232
	.equ	COEF,      240
	.equ	OMC,       248
	.equ	NU,        256
	.equ	CURL,      264		/* 7 doubles: left-face state of current cell  */
	.equ	CURR,      320		/* 7 doubles: right-face state of current cell */
	.equ	PREVR,     376		/* 7 doubles: right-face state of cell c-1     */
	.equ	FLUX5,     432		/* 5 doubles: face flux                        */
	.equ	PFL,       472		/* 5 doubles: left physical flux               */
	.equ	PFR,       512		/* 5 doubles: right physical flux              */
	.equ	UL,        552		/* 5 doubles: left conserved vector            */
	.equ	UR,        592		/* 5 doubles: right conserved vector           */
	.equ	CLS,       632		/* left sound speed                            */
	.equ	CRS,       640		/* right sound speed                           */
	.equ	SLS,       648		/* SL                                          */
	.equ	SRS,       656		/* SR                                          */
	.equ	QSS,       664		/* contact speed qs                            */
	.equ	PSS,       672		/* star pressure ps                            */
	.equ	FRAME,     704

/* ---- macros ---- */

/* Flag zero-flux condition: 0 < x < tiny  -> jump to .Lzero */
	.macro ZCHK x
	movsd	\x(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jbe	.Lzc_no\@
	ucomisd	TINY(%rsp), %xmm0
	jae	.Lzc_no\@
	jmp	.Lzero
.Lzc_no\@:
	.endm

/* Flattening contribution of one face j = c+m.
 * Arguments are byte displacements from the cell-c base %r13. */
	.macro COEFJ pp1, pm1, pp2, pm2, pj, gj, uu1, um1
	movsd	\pp1(%r13), %xmm0
	subsd	\pm1(%r13), %xmm0
	andpd	ABSMASK(%rip), %xmm0		/* d */
	movsd	\pp2(%r13), %xmm1
	subsd	\pm2(%r13), %xmm1
	andpd	ABSMASK(%rip), %xmm1
	maxsd	KTINY99(%rip), %xmm1		/* denom */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2			/* beta */
	movsd	\gj(%r13), %xmm3
	mulsd	\pj(%r13), %xmm3		/* gamma_j * p_j */
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4			/* z */
	movsd	K085(%rip), %xmm5
	subsd	%xmm2, %xmm5
	divsd	K01(%rip), %xmm5
	minsd	KONE(%rip), %xmm5
	maxsd	KZERO(%rip), %xmm5		/* t1 = clamp((0.85-beta)/0.1) */
	movsd	K075(%rip), %xmm6
	subsd	%xmm4, %xmm6
	divsd	KHALF(%rip), %xmm6
	minsd	KONE(%rip), %xmm6		/* t2 = min((0.75-z)/0.5, 1) */
	maxsd	%xmm6, %xmm5			/* val */
	movsd	\uu1(%r13), %xmm7
	ucomisd	\um1(%r13), %xmm7
	jae	.Lsk\@				/* not (u(j+1) < u(j-1)) -> val = 1 */
	minsd	%xmm5, %xmm15
.Lsk\@:
	.endm

/* Conserved vector and physical flux of one side.
 * src    : primitive state (7 doubles)
 * ucons  : output conserved vector (5 doubles)
 * pflux  : output physical flux (5 doubles)
 * csnd   : output sound speed */
	.macro SIDE src, ucons, pflux, csnd
	movsd	\src+0(%rsp), %xmm0		/* rho */
	movsd	\src+8(%rsp), %xmm1		/* u   */
	movsd	\src+16(%rsp), %xmm2		/* v   */
	movsd	\src+24(%rsp), %xmm3		/* w   */
	movsd	\src+32(%rsp), %xmm4		/* p   */
	movsd	\src+40(%rsp), %xmm5		/* gamma */
	movsd	\src+48(%rsp), %xmm6		/* e   */
	movapd	%xmm1, %xmm7
	mulsd	%xmm1, %xmm7
	movapd	%xmm2, %xmm8
	mulsd	%xmm2, %xmm8
	addsd	%xmm8, %xmm7
	movapd	%xmm3, %xmm8
	mulsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm7			/* u^2+v^2+w^2 */
	mulsd	%xmm0, %xmm7
	mulsd	KHALF(%rip), %xmm7		/* rho (u^2+v^2+w^2)/2 */
	addsd	%xmm6, %xmm7			/* E */
	movapd	%xmm0, %xmm8
	mulsd	%xmm1, %xmm8			/* rho u */
	movapd	%xmm0, %xmm9
	mulsd	%xmm2, %xmm9			/* rho v */
	movapd	%xmm0, %xmm10
	mulsd	%xmm3, %xmm10			/* rho w */
	movsd	%xmm0, \ucons+0(%rsp)
	movsd	%xmm8, \ucons+8(%rsp)
	movsd	%xmm9, \ucons+16(%rsp)
	movsd	%xmm10, \ucons+24(%rsp)
	movsd	%xmm7, \ucons+32(%rsp)
	/* physical flux */
	movsd	%xmm8, \pflux+0(%rsp)
	movapd	%xmm8, %xmm11
	mulsd	%xmm1, %xmm11
	addsd	%xmm4, %xmm11
	movsd	%xmm11, \pflux+8(%rsp)
	movapd	%xmm8, %xmm11
	mulsd	%xmm2, %xmm11
	movsd	%xmm11, \pflux+16(%rsp)
	movapd	%xmm8, %xmm11
	mulsd	%xmm3, %xmm11
	movsd	%xmm11, \pflux+24(%rsp)
	movapd	%xmm7, %xmm11
	addsd	%xmm4, %xmm11
	mulsd	%xmm1, %xmm11
	movsd	%xmm11, \pflux+32(%rsp)
	/* sound speed sqrt(gamma p / rho) */
	movapd	%xmm5, %xmm11
	mulsd	%xmm4, %xmm11
	divsd	%xmm0, %xmm11
	sqrtsd	%xmm11, %xmm11
	movsd	%xmm11, \csnd(%rsp)
	.endm

/* Conserved vector of the cell at displacement \off from %r13. */
	.macro CONSV off, out
	movsd	\off+0(%r13), %xmm0
	movsd	\off+8(%r13), %xmm1
	movsd	\off+16(%r13), %xmm2
	movsd	\off+24(%r13), %xmm3
	movsd	\off+48(%r13), %xmm4
	movapd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5
	mulsd	%xmm0, %xmm5
	mulsd	KHALF(%rip), %xmm5
	addsd	%xmm4, %xmm5
	movsd	%xmm0, \out+0(%rsp)
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, \out+8(%rsp)
	movapd	%xmm0, %xmm6
	mulsd	%xmm2, %xmm6
	movsd	%xmm6, \out+16(%rsp)
	movapd	%xmm0, %xmm6
	mulsd	%xmm3, %xmm6
	movsd	%xmm6, \out+24(%rsp)
	movsd	%xmm5, \out+32(%rsp)
	.endm

/* Star state flux on one side.
 * src    : primitive state of the side
 * ucons  : conserved vector of the side
 * pflux  : physical flux of the side
 * sslot  : stack slot holding S */
	.macro STAR src, ucons, pflux, sslot
	movsd	\sslot(%rsp), %xmm0		/* S */
	movsd	QSS(%rsp), %xmm1		/* qs */
	movapd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2			/* S - qs */
	movsd	\src+8(%rsp), %xmm3		/* u */
	movapd	%xmm0, %xmm4
	subsd	%xmm3, %xmm4			/* S - u */
	divsd	%xmm2, %xmm4			/* r */
	movsd	\ucons+0(%rsp), %xmm5		/* rho */
	mulsd	%xmm4, %xmm5			/* star0 = rho r */
	movapd	%xmm5, %xmm6
	mulsd	%xmm1, %xmm6			/* star1 = rho r qs */
	movsd	\ucons+16(%rsp), %xmm7
	mulsd	%xmm4, %xmm7			/* star2 = rho v r */
	movsd	\ucons+24(%rsp), %xmm8
	mulsd	%xmm4, %xmm8			/* star3 = rho w r */
	movsd	\ucons+32(%rsp), %xmm9
	mulsd	%xmm4, %xmm9			/* E r */
	movsd	PSS(%rsp), %xmm10
	mulsd	%xmm1, %xmm10			/* ps qs */
	movsd	\src+32(%rsp), %xmm11		/* p */
	mulsd	%xmm3, %xmm11			/* p u */
	subsd	%xmm11, %xmm10			/* ps qs - p u */
	divsd	%xmm2, %xmm10			/* / (S - qs) */
	addsd	%xmm10, %xmm9			/* star4 */
	/* flux = pflux + S (star - U) */
	movapd	%xmm5, %xmm10
	subsd	\ucons+0(%rsp), %xmm10
	mulsd	%xmm0, %xmm10
	addsd	\pflux+0(%rsp), %xmm10
	movsd	%xmm10, FLUX5+0(%rsp)
	movapd	%xmm6, %xmm10
	subsd	\ucons+8(%rsp), %xmm10
	mulsd	%xmm0, %xmm10
	addsd	\pflux+8(%rsp), %xmm10
	movsd	%xmm10, FLUX5+8(%rsp)
	movapd	%xmm7, %xmm10
	subsd	\ucons+16(%rsp), %xmm10
	mulsd	%xmm0, %xmm10
	addsd	\pflux+16(%rsp), %xmm10
	movsd	%xmm10, FLUX5+16(%rsp)
	movapd	%xmm8, %xmm10
	subsd	\ucons+24(%rsp), %xmm10
	mulsd	%xmm0, %xmm10
	addsd	\pflux+24(%rsp), %xmm10
	movsd	%xmm10, FLUX5+24(%rsp)
	movapd	%xmm9, %xmm10
	subsd	\ucons+32(%rsp), %xmm10
	mulsd	%xmm0, %xmm10
	addsd	\pflux+32(%rsp), %xmm10
	movsd	%xmm10, FLUX5+32(%rsp)
	.endm

/* ---- entry ---- */
spark_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$FRAME, %rsp

	movq	%rdi, NARG(%rsp)
	movq	%rsi, QARG(%rsp)
	movq	%rdx, SHARG(%rsp)
	movq	%rcx, HYB(%rsp)
	movq	%r8, FLARG(%rsp)
	movsd	%xmm0, TINY(%rsp)
	movsd	%xmm1, SMALLDENS(%rsp)
	movsd	%xmm2, SMALLPRES(%rsp)
	movsd	%xmm3, CVISC(%rsp)

	movq	$-1, %r12			/* c runs from -1 to n */

/* ================= per-cell loop ================= */
.Lcell:
	leaq	4(%r12), %rax
	imulq	$56, %rax, %rax
	addq	QARG(%rsp), %rax
	movq	%rax, %r13			/* r13 = &cell c */

	/* ---- step 1: flattening coefficient ---- */
	movsd	KONE(%rip), %xmm15
	COEFJ	32, -80, 88, -136, -24, -16, 8, -104		/* j = c-1 */
	COEFJ	88, -24, 144, -80, 32, 40, 64, -48		/* j = c   */
	COEFJ	144, 32, 200, -24, 88, 96, 120, 8		/* j = c+1 */
	movsd	%xmm15, COEF(%rsp)
	movsd	KONE(%rip), %xmm0
	subsd	%xmm15, %xmm0
	movsd	%xmm0, OMC(%rsp)

	/* ---- step 2: reconstruction, per variable ---- */
	xorl	%ebx, %ebx
.Lvar:
	leaq	(%r13,%rbx,8), %r14
	movsd	-112(%r14), %xmm0		/* s0 */
	movsd	-56(%r14), %xmm1		/* s1 */
	movsd	(%r14), %xmm2			/* s2 */
	movsd	56(%r14), %xmm3			/* s3 */
	movsd	112(%r14), %xmm4		/* s4 */

	/* b1 -> xmm10 */
	movapd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5			/* 2 s1 */
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6			/* s0 - 2 s1 */
	addsd	%xmm2, %xmm6			/* A1 */
	addsd	%xmm5, %xmm5			/* 4 s1 */
	movapd	%xmm0, %xmm7
	subsd	%xmm5, %xmm7			/* s0 - 4 s1 */
	movapd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5			/* 2 s2 */
	addsd	%xmm2, %xmm5			/* 3 s2 */
	addsd	%xmm5, %xmm7			/* B1 */
	mulsd	%xmm6, %xmm6
	mulsd	K13(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	K14(%rip), %xmm7
	movapd	%xmm6, %xmm10
	addsd	%xmm7, %xmm10

	/* b2 -> xmm11 */
	movapd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5			/* 2 s2 */
	movapd	%xmm1, %xmm6
	subsd	%xmm5, %xmm6			/* s1 - 2 s2 */
	addsd	%xmm3, %xmm6			/* A2 */
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7			/* B2 = s1 - s3 */
	mulsd	%xmm6, %xmm6
	mulsd	K13(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	K14(%rip), %xmm7
	movapd	%xmm6, %xmm11
	addsd	%xmm7, %xmm11

	/* b3 -> xmm12 */
	movapd	%xmm3, %xmm5
	addsd	%xmm3, %xmm5			/* 2 s3 */
	movapd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6			/* s2 - 2 s3 */
	addsd	%xmm4, %xmm6			/* A3 */
	addsd	%xmm5, %xmm5			/* 4 s3 */
	movapd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7			/* 2 s2 */
	addsd	%xmm2, %xmm7			/* 3 s2 */
	subsd	%xmm5, %xmm7			/* 3 s2 - 4 s3 */
	addsd	%xmm4, %xmm7			/* B3 */
	mulsd	%xmm6, %xmm6
	mulsd	K13(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	K14(%rip), %xmm7
	movapd	%xmm6, %xmm12
	addsd	%xmm7, %xmm12

	/* tau = |b1 - b3| -> xmm9 */
	movapd	%xmm10, %xmm9
	subsd	%xmm12, %xmm9
	andpd	ABSMASK(%rip), %xmm9

	/* c1 -> xmm13 */
	movapd	%xmm10, %xmm5
	addsd	KEPS(%rip), %xmm5
	movapd	%xmm9, %xmm13
	divsd	%xmm5, %xmm13
	addsd	KONE(%rip), %xmm13
	/* c2 -> xmm14 */
	movapd	%xmm11, %xmm5
	addsd	KEPS(%rip), %xmm5
	movapd	%xmm9, %xmm14
	divsd	%xmm5, %xmm14
	addsd	KONE(%rip), %xmm14
	/* c3 -> xmm15 */
	movapd	%xmm12, %xmm5
	addsd	KEPS(%rip), %xmm5
	movapd	%xmm9, %xmm15
	divsd	%xmm5, %xmm15
	addsd	KONE(%rip), %xmm15

	/* right-face polynomial numerators -> xmm5 */
	movapd	%xmm0, %xmm5
	addsd	%xmm0, %xmm5			/* 2 s0 */
	movapd	%xmm1, %xmm6
	mulsd	K7(%rip), %xmm6			/* 7 s1 */
	subsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	K11(%rip), %xmm6		/* 11 s2 */
	addsd	%xmm6, %xmm5			/* QR1 */
	movapd	%xmm2, %xmm6
	mulsd	K5(%rip), %xmm6			/* 5 s2 */
	movapd	%xmm3, %xmm7
	addsd	%xmm3, %xmm7			/* 2 s3 */
	addsd	%xmm7, %xmm6
	subsd	%xmm1, %xmm6			/* QR2 */
	movapd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7			/* 2 s2 */
	movapd	%xmm3, %xmm8
	mulsd	K5(%rip), %xmm8			/* 5 s3 */
	addsd	%xmm8, %xmm7
	subsd	%xmm4, %xmm7			/* QR3 */
	/* weights 0.1 c1, 0.6 c2, 0.3 c3 */
	movapd	%xmm13, %xmm8
	mulsd	K01(%rip), %xmm8
	movapd	%xmm14, %xmm9
	mulsd	K06(%rip), %xmm9
	movapd	%xmm15, %xmm10
	mulsd	K03(%rip), %xmm10
	movapd	%xmm8, %xmm11
	addsd	%xmm9, %xmm11
	addsd	%xmm10, %xmm11			/* wsum */
	mulsd	%xmm8, %xmm5
	mulsd	%xmm9, %xmm6
	mulsd	%xmm10, %xmm7
	addsd	%xmm6, %xmm5
	addsd	%xmm7, %xmm5
	mulsd	K6(%rip), %xmm11
	divsd	%xmm11, %xmm5			/* right value */
	movsd	%xmm5, CURR(%rsp,%rbx,8)

	/* left-face polynomial numerators -> xmm5 */
	movapd	%xmm1, %xmm5
	mulsd	K5(%rip), %xmm5			/* 5 s1 */
	movapd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6			/* 2 s2 */
	addsd	%xmm6, %xmm5
	subsd	%xmm0, %xmm5			/* QL1 */
	movapd	%xmm1, %xmm6
	addsd	%xmm1, %xmm6			/* 2 s1 */
	movapd	%xmm2, %xmm8
	mulsd	K5(%rip), %xmm8			/* 5 s2 */
	addsd	%xmm8, %xmm6
	subsd	%xmm3, %xmm6			/* QL2 */
	movapd	%xmm2, %xmm7
	mulsd	K11(%rip), %xmm7		/* 11 s2 */
	movapd	%xmm3, %xmm8
	mulsd	K7(%rip), %xmm8			/* 7 s3 */
	subsd	%xmm8, %xmm7
	movapd	%xmm4, %xmm8
	addsd	%xmm4, %xmm8			/* 2 s4 */
	addsd	%xmm8, %xmm7			/* QL3 */
	/* weights 0.3 c1, 0.6 c2, 0.1 c3 */
	movapd	%xmm13, %xmm8
	mulsd	K03(%rip), %xmm8
	movapd	%xmm14, %xmm9
	mulsd	K06(%rip), %xmm9
	movapd	%xmm15, %xmm10
	mulsd	K01(%rip), %xmm10
	movapd	%xmm8, %xmm11
	addsd	%xmm9, %xmm11
	addsd	%xmm10, %xmm11			/* wsum */
	mulsd	%xmm8, %xmm5
	mulsd	%xmm9, %xmm6
	mulsd	%xmm10, %xmm7
	addsd	%xmm6, %xmm5
	addsd	%xmm7, %xmm5
	mulsd	K6(%rip), %xmm11
	divsd	%xmm11, %xmm5			/* left value */
	movsd	%xmm5, CURL(%rsp,%rbx,8)

	/* mixing with the cell value and monotonicity check (s2 in xmm2) */
	movsd	CURR(%rsp,%rbx,8), %xmm6
	mulsd	COEF(%rsp), %xmm6
	movapd	%xmm2, %xmm7
	mulsd	OMC(%rsp), %xmm7
	addsd	%xmm7, %xmm6			/* right' */
	movsd	CURL(%rsp,%rbx,8), %xmm5
	mulsd	COEF(%rsp), %xmm5
	movapd	%xmm2, %xmm7
	mulsd	OMC(%rsp), %xmm7
	addsd	%xmm7, %xmm5			/* left' */
	movapd	%xmm6, %xmm7
	subsd	%xmm2, %xmm7			/* right' - s2 */
	movapd	%xmm2, %xmm8
	subsd	%xmm5, %xmm8			/* s2 - left' */
	mulsd	%xmm8, %xmm7
	xorpd	%xmm8, %xmm8
	ucomisd	%xmm8, %xmm7
	ja	.Lkeepv
	movapd	%xmm2, %xmm5
	movapd	%xmm2, %xmm6
.Lkeepv:
	movsd	%xmm6, CURR(%rsp,%rbx,8)
	movsd	%xmm5, CURL(%rsp,%rbx,8)

	incq	%rbx
	cmpq	$7, %rbx
	jl	.Lvar

	/* density floor and pressure floor for both face states */
	movsd	CURL+0(%rsp), %xmm0
	maxsd	SMALLDENS(%rsp), %xmm0
	movsd	%xmm0, CURL+0(%rsp)
	movsd	CURR+0(%rsp), %xmm0
	maxsd	SMALLDENS(%rsp), %xmm0
	movsd	%xmm0, CURR+0(%rsp)
	movsd	CURL+32(%rsp), %xmm0
	maxsd	SMALLPRES(%rsp), %xmm0
	movsd	%xmm0, CURL+32(%rsp)
	movsd	CURR+32(%rsp), %xmm0
	maxsd	SMALLPRES(%rsp), %xmm0
	movsd	%xmm0, CURR+32(%rsp)

	cmpq	$0, %r12
	jl	.Lafter				/* cell -1 has no face */

	/* ---- step 3: Riemann solver for face f = c ---- */
	ZCHK	PREVR+0
	ZCHK	CURL+0
	ZCHK	PREVR+32
	ZCHK	CURL+32

	SIDE	PREVR, UL, PFL, CLS
	SIDE	CURL, UR, PFR, CRS

	movsd	PREVR+8(%rsp), %xmm0		/* uL */
	movsd	CLS(%rsp), %xmm1		/* cL */
	movsd	CURL+8(%rsp), %xmm2		/* uR */
	movsd	CRS(%rsp), %xmm3		/* cR */
	movapd	%xmm0, %xmm4
	subsd	%xmm1, %xmm4			/* uL - cL */
	movapd	%xmm2, %xmm5
	subsd	%xmm3, %xmm5			/* uR - cR */
	minsd	%xmm5, %xmm4
	movsd	%xmm4, SLS(%rsp)		/* SL */
	movapd	%xmm0, %xmm6
	addsd	%xmm1, %xmm6			/* uL + cL */
	movapd	%xmm2, %xmm7
	addsd	%xmm3, %xmm7			/* uR + cR */
	maxsd	%xmm7, %xmm6
	movsd	%xmm6, SRS(%rsp)		/* SR */

	cmpq	$0, HYB(%rsp)
	je	.Lhllc
	movq	SHARG(%rsp), %rax
	cmpq	$0, (%rax,%r12,8)		/* shock flag of cell f-1 */
	jne	.Lhll
	cmpq	$0, 8(%rax,%r12,8)		/* shock flag of cell f   */
	jne	.Lhll
	jmp	.Lhllc

/* ---- HLL (hybrid, shocked faces) ---- */
.Lhll:
	movsd	SLS(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lleft				/* SL > 0 */
	movsd	SRS(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lright				/* SR < 0 */
	xorl	%ecx, %ecx
.Lhllloop:
	movsd	SRS(%rsp), %xmm1
	movsd	SLS(%rsp), %xmm0
	movsd	PFL(%rsp,%rcx,8), %xmm2
	mulsd	%xmm1, %xmm2			/* SR FL */
	movsd	PFR(%rsp,%rcx,8), %xmm3
	mulsd	%xmm0, %xmm3			/* SL FR */
	subsd	%xmm3, %xmm2
	movsd	UR(%rsp,%rcx,8), %xmm4
	subsd	UL(%rsp,%rcx,8), %xmm4		/* UR - UL */
	movapd	%xmm1, %xmm5
	mulsd	%xmm0, %xmm5			/* SR SL */
	mulsd	%xmm5, %xmm4
	addsd	%xmm4, %xmm2
	movapd	%xmm1, %xmm6
	subsd	%xmm0, %xmm6			/* SR - SL */
	divsd	%xmm6, %xmm2
	movsd	%xmm2, FLUX5(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jl	.Lhllloop
	jmp	.Lvisc

/* ---- HLLC (default) ---- */
.Lhllc:
	movsd	SLS(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lleft				/* SL >= 0 */
	/* qs = (rhoR uR (SR-uR) - rhoL uL (SL-uL) + pL - pR) / (rhoR (SR-uR) - rhoL (SL-uL)) */
	movsd	SRS(%rsp), %xmm0
	movsd	CURL+8(%rsp), %xmm1		/* uR */
	movsd	CURL+0(%rsp), %xmm2		/* rhoR */
	movapd	%xmm0, %xmm3
	subsd	%xmm1, %xmm3			/* SR - uR */
	mulsd	%xmm3, %xmm2			/* AR = rhoR (SR-uR) */
	movapd	%xmm2, %xmm4
	mulsd	%xmm1, %xmm4			/* uR AR */
	movsd	SLS(%rsp), %xmm0
	movsd	PREVR+8(%rsp), %xmm5		/* uL */
	movsd	PREVR+0(%rsp), %xmm6		/* rhoL */
	movapd	%xmm0, %xmm3
	subsd	%xmm5, %xmm3			/* SL - uL */
	mulsd	%xmm3, %xmm6			/* AL = rhoL (SL-uL) */
	movapd	%xmm6, %xmm7
	mulsd	%xmm5, %xmm7			/* uL AL */
	movapd	%xmm4, %xmm8
	subsd	%xmm7, %xmm8			/* uR AR - uL AL */
	addsd	PREVR+32(%rsp), %xmm8		/* + pL */
	subsd	CURL+32(%rsp), %xmm8		/* - pR */
	movapd	%xmm2, %xmm9
	subsd	%xmm6, %xmm9			/* AR - AL */
	divsd	%xmm9, %xmm8			/* qs */
	movsd	%xmm8, QSS(%rsp)
	/* ps = AL (qs - uL) + pL */
	movapd	%xmm8, %xmm10
	subsd	%xmm5, %xmm10
	mulsd	%xmm6, %xmm10
	addsd	PREVR+32(%rsp), %xmm10
	movsd	%xmm10, PSS(%rsp)

	movsd	QSS(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lstar_left			/* qs >= 0 */
	movsd	SRS(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.Lstar_right			/* qs < 0 and SR >= 0 */
	jmp	.Lright				/* SR < 0 */
.Lstar_left:
	STAR	PREVR, UL, PFL, SLS
	jmp	.Lvisc
.Lstar_right:
	STAR	CURL, UR, PFR, SRS
	jmp	.Lvisc

/* ---- physical fluxes and zero flux ---- */
.Lleft:
	xorl	%ecx, %ecx
.Lcpl:
	movsd	PFL(%rsp,%rcx,8), %xmm0
	movsd	%xmm0, FLUX5(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jl	.Lcpl
	jmp	.Lvisc

.Lright:
	xorl	%ecx, %ecx
.Lcpr:
	movsd	PFR(%rsp,%rcx,8), %xmm0
	movsd	%xmm0, FLUX5(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jl	.Lcpr
	jmp	.Lvisc

.Lzero:
	movq	$0, FLUX5+0(%rsp)
	movq	$0, FLUX5+8(%rsp)
	movq	$0, FLUX5+16(%rsp)
	movq	$0, FLUX5+24(%rsp)
	movq	$0, FLUX5+32(%rsp)
	jmp	.Lvisc

/* ---- step 4: viscosity, then store the face flux ---- */
.Lvisc:
	/* nu = cvisc * max(uA - uB, 0), A = cell c-1, B = cell c */
	movsd	-48(%r13), %xmm0		/* uA */
	subsd	8(%r13), %xmm0			/* uA - uB */
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	CVISC(%rsp), %xmm0
	movsd	%xmm0, NU(%rsp)

	CONSV	-56, UL
	CONSV	0, UR

	xorl	%ecx, %ecx
.Lvl:
	movsd	UL(%rsp,%rcx,8), %xmm1
	subsd	UR(%rsp,%rcx,8), %xmm1
	mulsd	NU(%rsp), %xmm1
	addsd	FLUX5(%rsp,%rcx,8), %xmm1
	movsd	%xmm1, FLUX5(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jl	.Lvl

	movq	FLARG(%rsp), %rdx
	imulq	$40, %r12, %rax
	addq	%rax, %rdx
	xorl	%ecx, %ecx
.Lst:
	movsd	FLUX5(%rsp,%rcx,8), %xmm0
	movsd	%xmm0, (%rdx,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jl	.Lst

/* ---- advance to next cell ---- */
.Lafter:
	xorl	%ecx, %ecx
.Lcp:
	movsd	CURR(%rsp,%rcx,8), %xmm0
	movsd	%xmm0, PREVR(%rsp,%rcx,8)
	incq	%rcx
	cmpq	$7, %rcx
	jl	.Lcp

	incq	%r12
	cmpq	NARG(%rsp), %r12
	jle	.Lcell

	addq	$FRAME, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	spark_faceflux, .-spark_faceflux

/* ---- constants ---- */
	.section .rodata
	.align	16
ABSMASK:	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.align	8
KONE:		.double	1.0
KZERO:		.double	0.0
KHALF:		.double	0.5
K085:		.double	0.85
K075:		.double	0.75
K01:		.double	0.1
K03:		.double	0.3
K06:		.double	0.6
K13:		.double	1.0833333333333333
K14:		.double	0.25
K5:		.double	5.0
K6:		.double	6.0
K7:		.double	7.0
K11:		.double	11.0
KEPS:		.double	1e-36
KTINY99:	.double	1e-99

	.section .note.GNU-stack,"",@progbits
