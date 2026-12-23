/* ni_faceflux: x86-64 SysV, GNU as (AT&T). SSE2 only, no calls. */
	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

/* ---- stack frame slots (byte offsets from %rsp) ---- */
	.equ PREVP,   0          /* prevp[7]  (L state for face)        */
	.equ QM,      56         /* qm[7]                               */
	.equ QP,      112        /* qp[7]                               */
	.equ UL,      168        /* ul[5] (also ua in cvisc)            */
	.equ UR,      208        /* ur[5] (also ub in cvisc)            */
	.equ FL,      248        /* fl[5]                               */
	.equ FR,      288        /* fr[5]                               */
	.equ US,      328        /* us[5]                               */
	.equ TINY_S,  368
	.equ SDEN_S,  376
	.equ SPRES_S, 384
	.equ CVIS_S,  392
	.equ HYB_S,   400
	.equ FLAT_S,  408
	.equ HLL_S,   416
	.equ SL_S,    424
	.equ SR_S,    432
	.equ CON_S,   440
	.equ PST_S,   448
	.equ UPT_S,   456
	.equ CP1_S,   464
	.equ CP2_S,   472
	.equ CP3_S,   480
	.equ CM1_S,   488
	.equ CM2_S,   496
	.equ CM3_S,   504
	.equ B1_S,    512
	.equ B2_S,    520
	.equ B3_S,    528
	.equ TAU_S,   536
	.equ NU_S,    544
	.equ FRAME,   560

/* ---- macro: cons(src, dst); src/dst are base regs + displacement ---- */
	.macro CONS sbase, sdisp, dbase, ddisp
	movsd	\sdisp+0(\sbase), %xmm0	/* d   */
	movsd	\sdisp+8(\sbase), %xmm1	/* vx  */
	movsd	\sdisp+16(\sbase), %xmm2	/* vy  */
	movsd	\sdisp+24(\sbase), %xmm3	/* vz  */
	movsd	\sdisp+48(\sbase), %xmm6	/* rhoe */
	movsd	%xmm0, \ddisp+0(\dbase)
	movapd	%xmm0, %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm4, \ddisp+8(\dbase)
	movapd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm4
	movsd	%xmm4, \ddisp+16(\dbase)
	movapd	%xmm0, %xmm4
	mulsd	%xmm3, %xmm4
	movsd	%xmm4, \ddisp+24(\dbase)
	movapd	%xmm1, %xmm4
	mulsd	%xmm1, %xmm4
	movapd	%xmm2, %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4
	movapd	%xmm3, %xmm5
	mulsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm4
	movsd	KH(%rip), %xmm5
	mulsd	%xmm0, %xmm5
	mulsd	%xmm4, %xmm5
	addsd	%xmm6, %xmm5
	movsd	%xmm5, \ddisp+32(\dbase)
	.endm

/* ---- macro: phys(prim at pdisp, cons at udisp, flux at fdisp), rsp-based ---- */
	.macro PHYS pdisp, udisp, fdisp
	movsd	\pdisp+8(%rsp), %xmm7		/* un */
	movsd	\udisp+0(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, \fdisp+0(%rsp)
	movsd	\udisp+8(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	\pdisp+32(%rsp), %xmm0
	movsd	%xmm0, \fdisp+8(%rsp)
	movsd	\udisp+16(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, \fdisp+16(%rsp)
	movsd	\udisp+24(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, \fdisp+24(%rsp)
	movsd	\udisp+32(%rsp), %xmm0
	addsd	\pdisp+32(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, \fdisp+32(%rsp)
	.endm

/* ---- macro: star(prim, cons, bound at bslot), then F[v] = f[v] + bound*(us[v]-u[v]) ---- */
	.macro STAR pdisp, udisp, bslot, fdisp
	movsd	\bslot(%rsp), %xmm8		/* bound */
	movsd	\pdisp+8(%rsp), %xmm9		/* un    */
	movapd	%xmm8, %xmm10
	subsd	%xmm9, %xmm10			/* numer */
	movsd	CON_S(%rsp), %xmm11		/* contact */
	movapd	%xmm8, %xmm12
	subsd	%xmm11, %xmm12			/* denom */
	movsd	\pdisp+0(%rsp), %xmm0
	mulsd	%xmm10, %xmm0
	divsd	%xmm12, %xmm0
	movsd	%xmm0, US+0(%rsp)		/* us0 */
	movapd	%xmm0, %xmm1
	mulsd	%xmm11, %xmm1
	movsd	%xmm1, US+8(%rsp)		/* us1 */
	movsd	\udisp+16(%rsp), %xmm0
	mulsd	%xmm10, %xmm0
	divsd	%xmm12, %xmm0
	movsd	%xmm0, US+16(%rsp)		/* us2 */
	movsd	\udisp+24(%rsp), %xmm0
	mulsd	%xmm10, %xmm0
	divsd	%xmm12, %xmm0
	movsd	%xmm0, US+24(%rsp)		/* us3 */
	movsd	\udisp+32(%rsp), %xmm0
	mulsd	%xmm10, %xmm0
	movsd	PST_S(%rsp), %xmm1
	mulsd	%xmm11, %xmm1
	addsd	%xmm1, %xmm0
	movsd	\pdisp+32(%rsp), %xmm1
	mulsd	%xmm9, %xmm1
	subsd	%xmm1, %xmm0
	divsd	%xmm12, %xmm0
	movsd	%xmm0, US+32(%rsp)		/* us4 */
	xorl	%r10d, %r10d
1:
	movsd	US(%rsp,%r10), %xmm0
	subsd	\udisp(%rsp,%r10), %xmm0
	mulsd	\bslot(%rsp), %xmm0
	addsd	\fdisp(%rsp,%r10), %xmm0
	movsd	%xmm0, (%r15,%r10)
	addq	$8, %r10
	cmpq	$40, %r10
	jb	1b
	.endm

/* ================================================================ */
ni_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$FRAME, %rsp

	movsd	%xmm0, TINY_S(%rsp)
	movsd	%xmm1, SDEN_S(%rsp)
	movsd	%xmm2, SPRES_S(%rsp)
	movsd	%xmm3, CVIS_S(%rsp)
	testq	%rcx, %rcx
	setne	%al
	movzbq	%al, %rax
	movq	%rax, HYB_S(%rsp)
	movq	%rdi, %r12			/* n */
	movq	%rsi, %r13			/* q */
	leaq	-8(%rdx), %rbp			/* shock - 8 (shock[c] at 8*c+8 index) */
	leaq	-40(%r8), %r15			/* flux - 40 */
	movq	$-1, %r14			/* c = -1 */
	leaq	112(%r13), %rbx			/* cell -1 */

.Lmain:
	/* ---------------- flattening(q, c) ---------------- */
	movsd	88(%rbx), %xmm0
	subsd	-24(%rbx), %xmm0		/* dp  */
	movsd	144(%rbx), %xmm1
	subsd	-80(%rbx), %xmm1		/* dp2 */
	andpd	ABSM(%rip), %xmm0
	andpd	ABSM(%rip), %xmm1
	movapd	%xmm1, %xmm2
	maxsd	KE99(%rip), %xmm2		/* dp2 > 1e-99 ? dp2 : 1e-99 */
	movapd	%xmm0, %xmm3
	divsd	%xmm2, %xmm3			/* b */
	movsd	40(%rbx), %xmm4
	mulsd	32(%rbx), %xmm4			/* gamc*pres */
	movapd	%xmm0, %xmm5
	divsd	%xmm4, %xmm5			/* z */
	movsd	K085(%rip), %xmm6
	subsd	%xmm3, %xmm6
	divsd	K01(%rip), %xmm6		/* (0.85-b)/0.10 */
	minsd	K1(%rip), %xmm6
	maxsd	KZ(%rip), %xmm6			/* a */
	movsd	K1(%rip), %xmm7			/* f = 1 */
	movsd	64(%rbx), %xmm8			/* vx(c+1) */
	ucomisd	8(%rbx), %xmm8			/* vx(c+1) < vx(c) ? */
	jae	.Lflat_done
	movsd	K075(%rip), %xmm9
	subsd	%xmm5, %xmm9
	divsd	KH(%rip), %xmm9			/* (0.75-z)/0.50 */
	minsd	K1(%rip), %xmm9			/* fz */
	movapd	%xmm6, %xmm7
	maxsd	%xmm9, %xmm7			/* max(a, fz) */
	minsd	K1(%rip), %xmm7
.Lflat_done:
	movsd	%xmm7, FLAT_S(%rsp)

	/* ---------------- reconstruct(q, c, f) ---------------- */
	xorl	%r10d, %r10d
.Lrec_loop:
	movsd	-112(%rbx,%r10), %xmm0		/* s0 */
	movsd	-56(%rbx,%r10), %xmm1		/* s1 */
	movsd	(%rbx,%r10), %xmm2		/* s2 */
	movsd	56(%rbx,%r10), %xmm3		/* s3 */
	movsd	112(%rbx,%r10), %xmm4		/* s4 */

	/* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
	movapd	%xmm0, %xmm5
	addsd	%xmm0, %xmm5
	movapd	%xmm1, %xmm6
	mulsd	K7(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	K11(%rip), %xmm6
	addsd	%xmm6, %xmm5
	divsd	K6(%rip), %xmm5
	movsd	%xmm5, CP1_S(%rsp)

	/* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
	movapd	%xmm2, %xmm5
	mulsd	K5(%rip), %xmm5
	subsd	%xmm1, %xmm5
	movapd	%xmm3, %xmm6
	addsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5
	divsd	K6(%rip), %xmm5
	movsd	%xmm5, CP2_S(%rsp)

	/* cp3 = (2*s2 + 5*s3 - s4)/6 */
	movapd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	K5(%rip), %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm4, %xmm5
	divsd	K6(%rip), %xmm5
	movsd	%xmm5, CP3_S(%rsp)

	/* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
	movapd	%xmm1, %xmm5
	mulsd	K5(%rip), %xmm5
	subsd	%xmm0, %xmm5
	movapd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	divsd	K6(%rip), %xmm5
	movsd	%xmm5, CM1_S(%rsp)

	/* cm2 = (2*s1 + 5*s2 - s3)/6 */
	movapd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	K5(%rip), %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm3, %xmm5
	divsd	K6(%rip), %xmm5
	movsd	%xmm5, CM2_S(%rsp)

	/* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
	movapd	%xmm2, %xmm5
	mulsd	K11(%rip), %xmm5
	movapd	%xmm3, %xmm6
	mulsd	K7(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm4, %xmm6
	addsd	%xmm4, %xmm6
	addsd	%xmm6, %xmm5
	divsd	K6(%rip), %xmm5
	movsd	%xmm5, CM3_S(%rsp)

	/* b1 = 13/12*(t*t) + 0.25*(u*u), t = s0-2s1+s2, u = s0-4s1+3s2 */
	movapd	%xmm1, %xmm5
	addsd	%xmm1, %xmm5
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6
	movapd	%xmm1, %xmm5
	mulsd	K4(%rip), %xmm5
	movapd	%xmm0, %xmm7
	subsd	%xmm5, %xmm7
	movapd	%xmm2, %xmm5
	mulsd	K3(%rip), %xmm5
	addsd	%xmm5, %xmm7
	mulsd	%xmm6, %xmm6
	mulsd	K1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	KQ(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, B1_S(%rsp)

	/* b2: t = s1-2s2+s3, u = s1-s3 */
	movapd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5
	movapd	%xmm1, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm3, %xmm6
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7
	mulsd	%xmm6, %xmm6
	mulsd	K1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	KQ(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, B2_S(%rsp)

	/* b3: t = s2-2s3+s4, u = 3s2-4s3+s4 */
	movapd	%xmm3, %xmm5
	addsd	%xmm3, %xmm5
	movapd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6
	movapd	%xmm2, %xmm7
	mulsd	K3(%rip), %xmm7
	movapd	%xmm3, %xmm5
	mulsd	K4(%rip), %xmm5
	subsd	%xmm5, %xmm7
	addsd	%xmm4, %xmm7
	mulsd	%xmm6, %xmm6
	mulsd	K1312(%rip), %xmm6
	mulsd	%xmm7, %xmm7
	mulsd	KQ(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, B3_S(%rsp)

	/* tau = |b1 - b3| */
	movsd	B1_S(%rsp), %xmm5
	subsd	B3_S(%rsp), %xmm5
	andpd	ABSM(%rip), %xmm5
	movsd	%xmm5, TAU_S(%rsp)

	/* bk = 1 + tau/(bk + 1e-36) */
	movsd	B1_S(%rsp), %xmm6
	addsd	KE36(%rip), %xmm6
	movsd	TAU_S(%rsp), %xmm7
	divsd	%xmm6, %xmm7
	addsd	K1(%rip), %xmm7
	movsd	%xmm7, B1_S(%rsp)

	movsd	B2_S(%rsp), %xmm6
	addsd	KE36(%rip), %xmm6
	movsd	TAU_S(%rsp), %xmm7
	divsd	%xmm6, %xmm7
	addsd	K1(%rip), %xmm7
	movsd	%xmm7, B2_S(%rsp)

	movsd	B3_S(%rsp), %xmm6
	addsd	KE36(%rip), %xmm6
	movsd	TAU_S(%rsp), %xmm7
	divsd	%xmm6, %xmm7
	addsd	K1(%rip), %xmm7
	movsd	%xmm7, B3_S(%rsp)

	/* up: w = (0.1 b1, 0.6 b2, 0.3 b3) */
	movsd	B1_S(%rsp), %xmm5
	mulsd	K01(%rip), %xmm5
	movsd	B2_S(%rsp), %xmm6
	mulsd	K06(%rip), %xmm6
	movsd	B3_S(%rsp), %xmm7
	mulsd	K03(%rip), %xmm7
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	movapd	%xmm5, %xmm9
	divsd	%xmm8, %xmm9
	mulsd	CP1_S(%rsp), %xmm9
	movapd	%xmm6, %xmm10
	divsd	%xmm8, %xmm10
	mulsd	CP2_S(%rsp), %xmm10
	movapd	%xmm7, %xmm11
	divsd	%xmm8, %xmm11
	mulsd	CP3_S(%rsp), %xmm11
	addsd	%xmm10, %xmm9
	addsd	%xmm11, %xmm9
	movsd	%xmm9, UPT_S(%rsp)		/* up (raw) */

	/* um: w = (0.3 b1, 0.6 b2, 0.1 b3) */
	movsd	B1_S(%rsp), %xmm5
	mulsd	K03(%rip), %xmm5
	movsd	B2_S(%rsp), %xmm6
	mulsd	K06(%rip), %xmm6
	movsd	B3_S(%rsp), %xmm7
	mulsd	K01(%rip), %xmm7
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	movapd	%xmm5, %xmm9
	divsd	%xmm8, %xmm9
	mulsd	CM1_S(%rsp), %xmm9
	movapd	%xmm6, %xmm10
	divsd	%xmm8, %xmm10
	mulsd	CM2_S(%rsp), %xmm10
	movapd	%xmm7, %xmm11
	divsd	%xmm8, %xmm11
	mulsd	CM3_S(%rsp), %xmm11
	addsd	%xmm10, %xmm9
	addsd	%xmm11, %xmm9			/* um (raw) in xmm9 */

	/* blend with f */
	movsd	FLAT_S(%rsp), %xmm8		/* f */
	movapd	%xmm8, %xmm10
	mulsd	%xmm9, %xmm10			/* f*um */
	movsd	K1(%rip), %xmm11
	subsd	%xmm8, %xmm11			/* 1-f */
	mulsd	%xmm2, %xmm11			/* (1-f)*s2 */
	addsd	%xmm11, %xmm10			/* um */
	movsd	UPT_S(%rsp), %xmm12
	mulsd	%xmm8, %xmm12			/* f*up */
	addsd	%xmm11, %xmm12			/* up */

	/* if ((up-s2)*(s2-um) <= 0) um = up = s2 */
	movapd	%xmm12, %xmm13
	subsd	%xmm2, %xmm13
	movapd	%xmm2, %xmm14
	subsd	%xmm10, %xmm14
	mulsd	%xmm14, %xmm13
	ucomisd	KZ(%rip), %xmm13
	ja	.Lrec_store
	movapd	%xmm2, %xmm10
	movapd	%xmm2, %xmm12
.Lrec_store:
	movsd	%xmm10, QM(%rsp,%r10)
	movsd	%xmm12, QP(%rsp,%r10)
	addq	$8, %r10
	cmpq	$56, %r10
	jb	.Lrec_loop

	/* density / pressure floors */
	movsd	QM+0(%rsp), %xmm0
	maxsd	SDEN_S(%rsp), %xmm0
	movsd	%xmm0, QM+0(%rsp)
	movsd	QM+32(%rsp), %xmm0
	maxsd	SPRES_S(%rsp), %xmm0
	movsd	%xmm0, QM+32(%rsp)
	movsd	QP+0(%rsp), %xmm0
	maxsd	SDEN_S(%rsp), %xmm0
	movsd	%xmm0, QP+0(%rsp)
	movsd	QP+32(%rsp), %xmm0
	maxsd	SPRES_S(%rsp), %xmm0
	movsd	%xmm0, QP+32(%rsp)

	/* ---------------- faces (c >= 0 only) ---------------- */
	cmpq	$0, %r14
	jl	.Lnoflux

	/* hll = hybrid && (shock[c] || shock[c+1]) */
	movq	$0, HLL_S(%rsp)
	cmpq	$0, HYB_S(%rsp)
	je	.Lhll_set
	cmpq	$0, (%rbp)
	jne	.Lhll_one
	cmpq	$0, 8(%rbp)
	je	.Lhll_set
.Lhll_one:
	movq	$1, HLL_S(%rsp)
.Lhll_set:

	/* m = min(L.d, R.d, L.p, R.p) */
	movsd	PREVP+0(%rsp), %xmm0
	minsd	QM+0(%rsp), %xmm0
	minsd	PREVP+32(%rsp), %xmm0
	minsd	QM+32(%rsp), %xmm0
	ucomisd	TINY_S(%rsp), %xmm0
	jb	.Lzero

	/* al, ar */
	movsd	PREVP+40(%rsp), %xmm0
	mulsd	PREVP+32(%rsp), %xmm0
	divsd	PREVP+0(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	QM+40(%rsp), %xmm1
	mulsd	QM+32(%rsp), %xmm1
	divsd	QM+0(%rsp), %xmm1
	sqrtsd	%xmm1, %xmm1

	/* sl = min(L.vx-al, R.vx-ar), sr = max(L.vx+al, R.vx+ar) */
	movsd	PREVP+8(%rsp), %xmm2
	subsd	%xmm0, %xmm2
	movsd	QM+8(%rsp), %xmm3
	subsd	%xmm1, %xmm3
	minsd	%xmm3, %xmm2
	movsd	%xmm2, SL_S(%rsp)
	movsd	PREVP+8(%rsp), %xmm4
	addsd	%xmm0, %xmm4
	movsd	QM+8(%rsp), %xmm5
	addsd	%xmm1, %xmm5
	maxsd	%xmm5, %xmm4
	movsd	%xmm4, SR_S(%rsp)

	CONS	%rsp, PREVP, %rsp, UL
	CONS	%rsp, QM, %rsp, UR
	PHYS	PREVP, UL, FL
	PHYS	QM, UR, FR

	cmpq	$0, HLL_S(%rsp)
	je	.Lhllc

	/* ---- HLL ---- */
	movsd	SL_S(%rsp), %xmm2
	movsd	SR_S(%rsp), %xmm3
	xorpd	%xmm4, %xmm4
	ucomisd	%xmm4, %xmm2
	ja	.Lcpy_fl
	ucomisd	%xmm4, %xmm3
	jb	.Lcpy_fr
	movapd	%xmm3, %xmm6
	subsd	%xmm2, %xmm6			/* sr - sl */
	movapd	%xmm3, %xmm7
	mulsd	%xmm2, %xmm7			/* sr*sl */
	xorl	%r10d, %r10d
.Lhll_mid:
	movsd	FL(%rsp,%r10), %xmm0
	mulsd	%xmm3, %xmm0			/* sr*fl */
	movsd	FR(%rsp,%r10), %xmm1
	mulsd	%xmm2, %xmm1			/* sl*fr */
	subsd	%xmm1, %xmm0
	movsd	UR(%rsp,%r10), %xmm1
	subsd	UL(%rsp,%r10), %xmm1		/* ur-ul */
	mulsd	%xmm7, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm6, %xmm0
	movsd	%xmm0, (%r15,%r10)
	addq	$8, %r10
	cmpq	$40, %r10
	jb	.Lhll_mid
	jmp	.Lriem_done

	/* ---- HLLC ---- */
.Lhllc:
	movsd	SL_S(%rsp), %xmm2
	xorpd	%xmm4, %xmm4
	ucomisd	%xmm4, %xmm2
	jae	.Lcpy_fl
	movsd	SR_S(%rsp), %xmm3
	ucomisd	%xmm4, %xmm3
	jb	.Lcpy_fr

	/* lm = L.d*(sl-L.vx) -> xmm6 */
	movsd	PREVP+8(%rsp), %xmm5		/* L.vx */
	movapd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6
	mulsd	PREVP+0(%rsp), %xmm6
	/* rm = R.d*(sr-R.vx) -> xmm8 */
	movsd	QM+8(%rsp), %xmm7		/* R.vx */
	movapd	%xmm3, %xmm8
	subsd	%xmm7, %xmm8
	mulsd	QM+0(%rsp), %xmm8
	/* contact = (rm*R.vx - lm*L.vx + L.p - R.p)/(rm-lm) */
	movapd	%xmm8, %xmm9
	mulsd	%xmm7, %xmm9
	movapd	%xmm6, %xmm10
	mulsd	%xmm5, %xmm10
	subsd	%xmm10, %xmm9
	addsd	PREVP+32(%rsp), %xmm9
	subsd	QM+32(%rsp), %xmm9
	movapd	%xmm8, %xmm11
	subsd	%xmm6, %xmm11
	divsd	%xmm11, %xmm9
	movsd	%xmm9, CON_S(%rsp)
	/* pstar = lm*(contact-L.vx) + L.p */
	movapd	%xmm9, %xmm10
	subsd	%xmm5, %xmm10
	mulsd	%xmm6, %xmm10
	addsd	PREVP+32(%rsp), %xmm10
	movsd	%xmm10, PST_S(%rsp)

	ucomisd	%xmm4, %xmm9
	jb	.Lstar_R
	STAR	PREVP, UL, SL_S, FL
	jmp	.Lriem_done
.Lstar_R:
	STAR	QM, UR, SR_S, FR
	jmp	.Lriem_done

.Lzero:
	xorpd	%xmm0, %xmm0
	xorl	%r10d, %r10d
.Lzero_l:
	movsd	%xmm0, (%r15,%r10)
	addq	$8, %r10
	cmpq	$40, %r10
	jb	.Lzero_l
	jmp	.Lriem_done

.Lcpy_fl:
	xorl	%r10d, %r10d
.Lcpy_fl_l:
	movsd	FL(%rsp,%r10), %xmm0
	movsd	%xmm0, (%r15,%r10)
	addq	$8, %r10
	cmpq	$40, %r10
	jb	.Lcpy_fl_l
	jmp	.Lriem_done

.Lcpy_fr:
	xorl	%r10d, %r10d
.Lcpy_fr_l:
	movsd	FR(%rsp,%r10), %xmm0
	movsd	%xmm0, (%r15,%r10)
	addq	$8, %r10
	cmpq	$40, %r10
	jb	.Lcpy_fr_l

.Lriem_done:
	/* ---- artificial viscosity ---- */
	movsd	CVIS_S(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	je	.Lnoflux
	movsd	-48(%rbx), %xmm0		/* a.vx = Q(c-1,VELX) */
	subsd	8(%rbx), %xmm0			/* d = a.vx - b.vx */
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0			/* d > 0 ? d : 0 */
	mulsd	CVIS_S(%rsp), %xmm0
	movsd	%xmm0, NU_S(%rsp)
	CONS	%rbx, -56, %rsp, UL		/* ua = cons(Q(c-1)) */
	CONS	%rbx, 0, %rsp, UR		/* ub = cons(Q(c))   */
	xorl	%r10d, %r10d
.Lcv_l:
	movsd	UL(%rsp,%r10), %xmm0
	subsd	UR(%rsp,%r10), %xmm0
	mulsd	NU_S(%rsp), %xmm0
	addsd	(%r15,%r10), %xmm0
	movsd	%xmm0, (%r15,%r10)
	addq	$8, %r10
	cmpq	$40, %r10
	jb	.Lcv_l

.Lnoflux:
	/* prevp = qp */
	xorl	%r10d, %r10d
.Lcopy:
	movsd	QP(%rsp,%r10), %xmm0
	movsd	%xmm0, PREVP(%rsp,%r10)
	addq	$8, %r10
	cmpq	$56, %r10
	jb	.Lcopy

	/* advance c */
	addq	$56, %rbx
	addq	$40, %r15
	addq	$8, %rbp
	incq	%r14
	cmpq	%r12, %r14
	jle	.Lmain

	addq	$FRAME, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	ni_faceflux, .-ni_faceflux

	.section .rodata
	.align 16
ABSM:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.align 8
K1:	.double 1.0
KZ:	.double 0.0
K3:	.double 3.0
K4:	.double 4.0
K5:	.double 5.0
K6:	.double 6.0
K7:	.double 7.0
K11:	.double 11.0
KH:	.double 0.5
K1312:	.double 1.0833333333333333
KQ:	.double 0.25
K01:	.double 0.1
K06:	.double 0.6
K03:	.double 0.3
KE36:	.double 1e-36
KE99:	.double 1e-99
K085:	.double 0.85
K075:	.double 0.75

	.section .note.GNU-stack,"",@progbits
