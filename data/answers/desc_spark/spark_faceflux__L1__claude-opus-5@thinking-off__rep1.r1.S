/*
 *  spark_faceflux  --  WENO5 face reconstruction with flattening,
 *                      HLLC/HLL Riemann solver and artificial viscosity.
 *
 *  void spark_faceflux(long n, const double *q, const long *shock,
 *                      long hybrid, double tiny, double smalldens,
 *                      double smallpres, double cvisc, double *flux);
 *
 *  SysV AMD64:  rdi = n, rsi = q, rdx = shock, rcx = hybrid,
 *               xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres,
 *               xmm3 = cvisc,  flux is the single stack argument.
 *
 *  Only SSE2 scalar double instructions are used; no external calls.
 */

	.section .rodata
	.align	16
.LCabsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.LCone:		.double	1.0
.LChalf:	.double	0.5
.LCquarter:	.double	0.25
.LCthree:	.double	3.0
.LCfour:	.double	4.0
.LCfive:	.double	5.0
.LCsix:		.double	6.0
.LCseven:	.double	7.0
.LCeleven:	.double	11.0
.LC1312:	.double	1.08333333333333333333333333333333333
.LCt99:		.double	1.0e-99
.LCe36:		.double	1.0e-36
.LC085:		.double	0.85
.LC075:		.double	0.75
/* 0.85 - 0.75 evaluated in double precision */
.LCden1:	.quad	0x3fb9999999999998
/* 0.75 - 0.25 == 0.5 exactly */
.LCden2:	.double	0.5
.LCd01:		.double	0.1
.LCd06:		.double	0.6
.LCd03:		.double	0.3

/* ---------------- stack frame (offsets from %rbp, all negative) ---- *
 *  frame size 1024 bytes, deepest offset used is -528
 * ------------------------------------------------------------------ */
	.set	ARG_N,		-8
	.set	ARG_Q,		-16
	.set	ARG_SHOCK,	-24
	.set	ARG_HYB,	-32
	.set	ARG_TINY,	-40
	.set	ARG_SDENS,	-48
	.set	ARG_SPRES,	-56
	.set	ARG_CVISC,	-64
	.set	ARG_FLUX,	-72
	.set	FLATV,		-80
	.set	TMP1,		-88
	.set	TMP2,		-96
	.set	LEFTS,		-160	/* 7 doubles */
	.set	RIGHTS,		-224	/* 7 doubles */
	.set	PREVR,		-288	/* 7 doubles */
	.set	UL,		-328	/* 5 doubles */
	.set	UR,		-368	/* 5 doubles */
	.set	FLS,		-408	/* 5 doubles */
	.set	FRS,		-448	/* 5 doubles */
	.set	FOUT,		-488	/* 5 doubles */
	.set	CA,		-528	/* 5 doubles */
	.set	CB,		-568	/* 5 doubles */
	.set	SLV,		-576
	.set	SRV,		-584
	.set	ELV,		-592
	.set	ERV,		-600
	.set	QSV,		-608
	.set	PSV,		-616

/* ------------------------------------------------------------------ *
 *  MKSTATE: from the 7-value state at \sreg build U (\uoff),
 *           F (\foff) and E (\eoff).   clobbers xmm0-xmm7
 * ------------------------------------------------------------------ */
	.macro	MKSTATE	sreg, uoff, foff, eoff
	movsd	0(\sreg), %xmm0			/* rho */
	movsd	8(\sreg), %xmm1			/* u   */
	movsd	16(\sreg), %xmm2		/* v   */
	movsd	24(\sreg), %xmm3		/* w   */
	movsd	32(\sreg), %xmm4		/* p   */
	movapd	%xmm1, %xmm5
	mulsd	%xmm5, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6
	addsd	%xmm6, %xmm5			/* u^2+v^2+w^2 */
	movapd	%xmm0, %xmm6
	mulsd	.LChalf(%rip), %xmm6		/* 0.5*rho */
	mulsd	%xmm6, %xmm5
	addsd	48(\sreg), %xmm5		/* E */
	movsd	%xmm5, \eoff(%rbp)
	movsd	%xmm0, \uoff+0(%rbp)
	movapd	%xmm0, %xmm7
	mulsd	%xmm1, %xmm7			/* rho*u */
	movsd	%xmm7, \uoff+8(%rbp)
	movapd	%xmm0, %xmm6
	mulsd	%xmm2, %xmm6
	movsd	%xmm6, \uoff+16(%rbp)
	movapd	%xmm0, %xmm6
	mulsd	%xmm3, %xmm6
	movsd	%xmm6, \uoff+24(%rbp)
	movsd	%xmm5, \uoff+32(%rbp)
	movsd	%xmm7, \foff+0(%rbp)		/* rho*u */
	movapd	%xmm7, %xmm6
	mulsd	%xmm1, %xmm6
	addsd	%xmm4, %xmm6			/* rho*u*u + p */
	movsd	%xmm6, \foff+8(%rbp)
	movapd	%xmm7, %xmm6
	mulsd	%xmm2, %xmm6
	movsd	%xmm6, \foff+16(%rbp)
	movapd	%xmm7, %xmm6
	mulsd	%xmm3, %xmm6
	movsd	%xmm6, \foff+24(%rbp)
	movapd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6
	mulsd	%xmm1, %xmm6			/* (E+p)*u */
	movsd	%xmm6, \foff+32(%rbp)
	.endm

/* ------------------------------------------------------------------ *
 *  MKC: conserved vector of a raw cell state (viscosity term)
 *  clobbers xmm0-xmm5
 * ------------------------------------------------------------------ */
	.macro	MKC	sreg, doff
	movsd	0(\sreg), %xmm0			/* rho */
	movsd	%xmm0, \doff+0(%rbp)
	movsd	8(\sreg), %xmm1
	movsd	16(\sreg), %xmm2
	movsd	24(\sreg), %xmm3
	movapd	%xmm1, %xmm4
	mulsd	%xmm4, %xmm4
	movapd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	addsd	%xmm5, %xmm4
	movapd	%xmm3, %xmm5
	mulsd	%xmm5, %xmm5
	addsd	%xmm5, %xmm4			/* u^2+v^2+w^2 */
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, \doff+8(%rbp)
	mulsd	%xmm0, %xmm2
	movsd	%xmm2, \doff+16(%rbp)
	mulsd	%xmm0, %xmm3
	movsd	%xmm3, \doff+24(%rbp)
	mulsd	.LChalf(%rip), %xmm0		/* rho*0.5 */
	mulsd	%xmm4, %xmm0
	addsd	48(\sreg), %xmm0
	movsd	%xmm0, \doff+32(%rbp)
	.endm

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$1024, %rsp

	/* save all arguments.  The stack argument `flux` lives at
	   16(%rbp) : 8(%rbp) is the return address. */
	mov	%rdi, ARG_N(%rbp)
	mov	%rsi, ARG_Q(%rbp)
	mov	%rdx, ARG_SHOCK(%rbp)
	mov	%rcx, ARG_HYB(%rbp)
	movsd	%xmm0, ARG_TINY(%rbp)
	movsd	%xmm1, ARG_SDENS(%rbp)
	movsd	%xmm2, ARG_SPRES(%rbp)
	movsd	%xmm3, ARG_CVISC(%rbp)
	mov	16(%rbp), %rax			/* flux */
	mov	%rax, ARG_FLUX(%rbp)

	mov	%rdi, %r15			/* n */
	mov	%rsi, %rbx
	add	$168, %rbx			/* &q[7*(-1+4)] : cell -1 */
	mov	$-1, %r14			/* c */

/* ================================================================== *
 *  loop over cells c = -1 .. n
 * ================================================================== */
.Lcell:

/* ---------------- step 1 : flattening coefficient ----------------- */
	movsd	.LCone(%rip), %xmm15		/* m = 1 */
	mov	%rbx, %rax
	sub	$56, %rax			/* cell j = c-1 */
	mov	$3, %r12d
.Lflat:
	movsd	88(%rax), %xmm0			/* p[j+1] */
	subsd	-24(%rax), %xmm0		/* p[j-1] */
	andpd	.LCabsmask(%rip), %xmm0		/* d1 */
	movsd	144(%rax), %xmm1		/* p[j+2] */
	subsd	-80(%rax), %xmm1		/* p[j-2] */
	andpd	.LCabsmask(%rip), %xmm1		/* d2 */
	maxsd	.LCt99(%rip), %xmm1		/* max(d2,1e-99) */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2			/* beta */
	movsd	40(%rax), %xmm3			/* gamma[j] */
	mulsd	32(%rax), %xmm3			/* gamma*p */
	divsd	%xmm3, %xmm0			/* z */
	movsd	.LC085(%rip), %xmm4
	subsd	%xmm2, %xmm4
	divsd	.LCden1(%rip), %xmm4
	minsd	.LCone(%rip), %xmm4
	xorpd	%xmm5, %xmm5
	maxsd	%xmm5, %xmm4			/* g */
	movsd	64(%rax), %xmm6			/* u[j+1] */
	movsd	-48(%rax), %xmm7		/* u[j-1] */
	comisd	%xmm6, %xmm7			/* u[j-1] vs u[j+1] */
	ja	.Lflatsh			/* u[j+1] < u[j-1] */
	movsd	.LCone(%rip), %xmm4		/* g = 1 */
	jmp	.Lflatd
.Lflatsh:
	movsd	.LC075(%rip), %xmm8
	subsd	%xmm0, %xmm8
	divsd	.LCden2(%rip), %xmm8
	minsd	.LCone(%rip), %xmm8
	maxsd	%xmm8, %xmm4
.Lflatd:
	minsd	%xmm4, %xmm15			/* m = min(m,g) */
	add	$56, %rax
	dec	%r12d
	jnz	.Lflat
	movsd	%xmm15, FLATV(%rbp)

/* ---------------- step 2 : WENO5 face states ---------------------- */
	xor	%r13d, %r13d			/* 8*k */
.Lkloop:
	movsd	-112(%rbx,%r13), %xmm0		/* s0 */
	movsd	-56(%rbx,%r13), %xmm1		/* s1 */
	movsd	(%rbx,%r13), %xmm2		/* s2 */
	movsd	56(%rbx,%r13), %xmm3		/* s3 */
	movsd	112(%rbx,%r13), %xmm4		/* s4 */

	/* b1 */
	movapd	%xmm1, %xmm5
	addsd	%xmm5, %xmm5			/* 2*s1 */
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6			/* s0-2s1+s2 */
	mulsd	%xmm6, %xmm6
	mulsd	.LC1312(%rip), %xmm6
	movapd	%xmm1, %xmm7
	mulsd	.LCfour(%rip), %xmm7
	movapd	%xmm0, %xmm8
	subsd	%xmm7, %xmm8
	movapd	%xmm2, %xmm7
	mulsd	.LCthree(%rip), %xmm7
	addsd	%xmm7, %xmm8			/* s0-4s1+3s2 */
	mulsd	%xmm8, %xmm8
	mulsd	.LCquarter(%rip), %xmm8
	addsd	%xmm6, %xmm8			/* b1 */

	/* b2 */
	movapd	%xmm2, %xmm5
	addsd	%xmm5, %xmm5
	movapd	%xmm1, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.LC1312(%rip), %xmm6
	movapd	%xmm1, %xmm9
	subsd	%xmm3, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	.LCquarter(%rip), %xmm9
	addsd	%xmm6, %xmm9			/* b2 */

	/* b3 */
	movapd	%xmm3, %xmm5
	addsd	%xmm5, %xmm5
	movapd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.LC1312(%rip), %xmm6
	movapd	%xmm2, %xmm10
	mulsd	.LCthree(%rip), %xmm10
	movapd	%xmm3, %xmm7
	mulsd	.LCfour(%rip), %xmm7
	subsd	%xmm7, %xmm10
	addsd	%xmm4, %xmm10			/* 3s2-4s3+s4 */
	mulsd	%xmm10, %xmm10
	mulsd	.LCquarter(%rip), %xmm10
	addsd	%xmm6, %xmm10			/* b3 */

	/* tau and c1,c2,c3 */
	movapd	%xmm8, %xmm11
	subsd	%xmm10, %xmm11
	andpd	.LCabsmask(%rip), %xmm11	/* tau */

	movapd	%xmm8, %xmm5
	addsd	.LCe36(%rip), %xmm5
	movapd	%xmm11, %xmm12
	divsd	%xmm5, %xmm12
	addsd	.LCone(%rip), %xmm12		/* c1 */
	movapd	%xmm9, %xmm5
	addsd	.LCe36(%rip), %xmm5
	movapd	%xmm11, %xmm13
	divsd	%xmm5, %xmm13
	addsd	.LCone(%rip), %xmm13		/* c2 */
	movapd	%xmm10, %xmm5
	addsd	.LCe36(%rip), %xmm5
	movapd	%xmm11, %xmm14
	divsd	%xmm5, %xmm14
	addsd	.LCone(%rip), %xmm14		/* c3 */

	/* ---- right-hand (interface c+1/2) value ---- */
	movapd	%xmm12, %xmm5
	mulsd	.LCd01(%rip), %xmm5
	movapd	%xmm13, %xmm6
	mulsd	.LCd06(%rip), %xmm6
	movapd	%xmm14, %xmm7
	mulsd	.LCd03(%rip), %xmm7
	movapd	%xmm5, %xmm15
	addsd	%xmm6, %xmm15
	addsd	%xmm7, %xmm15
	divsd	%xmm15, %xmm5			/* w1 */
	divsd	%xmm15, %xmm6			/* w2 */
	divsd	%xmm15, %xmm7			/* w3 */

	movapd	%xmm0, %xmm8
	addsd	%xmm8, %xmm8			/* 2*s0 */
	movapd	%xmm1, %xmm9
	mulsd	.LCseven(%rip), %xmm9
	subsd	%xmm9, %xmm8
	movapd	%xmm2, %xmm9
	mulsd	.LCeleven(%rip), %xmm9
	addsd	%xmm9, %xmm8
	divsd	.LCsix(%rip), %xmm8
	mulsd	%xmm5, %xmm8

	movapd	%xmm2, %xmm9
	mulsd	.LCfive(%rip), %xmm9
	subsd	%xmm1, %xmm9
	movapd	%xmm3, %xmm10
	addsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	divsd	.LCsix(%rip), %xmm9
	mulsd	%xmm6, %xmm9
	addsd	%xmm9, %xmm8

	movapd	%xmm2, %xmm9
	addsd	%xmm9, %xmm9
	movapd	%xmm3, %xmm10
	mulsd	.LCfive(%rip), %xmm10
	addsd	%xmm10, %xmm9
	subsd	%xmm4, %xmm9
	divsd	.LCsix(%rip), %xmm9
	mulsd	%xmm7, %xmm9
	addsd	%xmm9, %xmm8			/* r */
	movsd	%xmm8, TMP1(%rbp)

	/* ---- left-hand (interface c-1/2) value ---- */
	movapd	%xmm12, %xmm5
	mulsd	.LCd03(%rip), %xmm5
	movapd	%xmm13, %xmm6
	mulsd	.LCd06(%rip), %xmm6
	movapd	%xmm14, %xmm7
	mulsd	.LCd01(%rip), %xmm7
	movapd	%xmm5, %xmm15
	addsd	%xmm6, %xmm15
	addsd	%xmm7, %xmm15
	divsd	%xmm15, %xmm5
	divsd	%xmm15, %xmm6
	divsd	%xmm15, %xmm7

	movapd	%xmm1, %xmm9
	mulsd	.LCfive(%rip), %xmm9
	subsd	%xmm0, %xmm9
	movapd	%xmm2, %xmm10
	addsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	divsd	.LCsix(%rip), %xmm9
	mulsd	%xmm5, %xmm9
	movapd	%xmm9, %xmm8

	movapd	%xmm1, %xmm9
	addsd	%xmm9, %xmm9
	movapd	%xmm2, %xmm10
	mulsd	.LCfive(%rip), %xmm10
	addsd	%xmm10, %xmm9
	subsd	%xmm3, %xmm9
	divsd	.LCsix(%rip), %xmm9
	mulsd	%xmm6, %xmm9
	addsd	%xmm9, %xmm8

	movapd	%xmm2, %xmm9
	mulsd	.LCeleven(%rip), %xmm9
	movapd	%xmm3, %xmm10
	mulsd	.LCseven(%rip), %xmm10
	subsd	%xmm10, %xmm9
	movapd	%xmm4, %xmm10
	addsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm9
	divsd	.LCsix(%rip), %xmm9
	mulsd	%xmm7, %xmm9
	addsd	%xmm9, %xmm8			/* l */

	/* ---- flattening blend ---- */
	movsd	FLATV(%rbp), %xmm12		/* m */
	movsd	.LCone(%rip), %xmm13
	subsd	%xmm12, %xmm13			/* 1-m */
	movapd	%xmm2, %xmm14
	mulsd	%xmm13, %xmm14			/* (1-m)*s2 */
	movsd	TMP1(%rbp), %xmm9
	mulsd	%xmm12, %xmm9
	addsd	%xmm14, %xmm9			/* r */
	mulsd	%xmm12, %xmm8
	addsd	%xmm14, %xmm8			/* l */

	/* ---- monotonicity reset ---- */
	movapd	%xmm9, %xmm10
	subsd	%xmm2, %xmm10			/* r - s2 */
	movapd	%xmm2, %xmm11
	subsd	%xmm8, %xmm11			/* s2 - l */
	mulsd	%xmm11, %xmm10
	xorpd	%xmm15, %xmm15
	comisd	%xmm15, %xmm10
	ja	.Lmono
	movapd	%xmm2, %xmm9
	movapd	%xmm2, %xmm8
.Lmono:
	movsd	%xmm9, RIGHTS(%rbp,%r13)
	movsd	%xmm8, LEFTS(%rbp,%r13)
	add	$8, %r13
	cmp	$56, %r13
	jb	.Lkloop

	/* floors on density and pressure */
	movsd	ARG_SDENS(%rbp), %xmm0
	movsd	RIGHTS+0(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, RIGHTS+0(%rbp)
	movsd	LEFTS+0(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, LEFTS+0(%rbp)
	movsd	ARG_SPRES(%rbp), %xmm0
	movsd	RIGHTS+32(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, RIGHTS+32(%rbp)
	movsd	LEFTS+32(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, LEFTS+32(%rbp)

	/* no face to compute for c = -1 */
	cmp	$0, %r14
	jl	.Lsaveprev

/* ================================================================== *
 *  step 3 : Riemann flux of face f = c,  L = PREVR, R = LEFTS
 * ================================================================== */
	lea	PREVR(%rbp), %r8		/* L */
	lea	LEFTS(%rbp), %r9		/* R */

	/* degenerate state test: any of rhoL,pL,rhoR,pR in (0,tiny) */
	movsd	ARG_TINY(%rbp), %xmm7
	xorpd	%xmm6, %xmm6
	movsd	0(%r8), %xmm0
	comisd	%xmm6, %xmm0
	jbe	.Lchk2
	comisd	%xmm0, %xmm7
	ja	.Lzeroflux
.Lchk2:
	movsd	32(%r8), %xmm0
	comisd	%xmm6, %xmm0
	jbe	.Lchk3
	comisd	%xmm0, %xmm7
	ja	.Lzeroflux
.Lchk3:
	movsd	0(%r9), %xmm0
	comisd	%xmm6, %xmm0
	jbe	.Lchk4
	comisd	%xmm0, %xmm7
	ja	.Lzeroflux
.Lchk4:
	movsd	32(%r9), %xmm0
	comisd	%xmm6, %xmm0
	jbe	.Lrsolve
	comisd	%xmm0, %xmm7
	ja	.Lzeroflux

.Lrsolve:
	/* sound speeds and signal speeds */
	movsd	40(%r8), %xmm0
	mulsd	32(%r8), %xmm0
	divsd	0(%r8), %xmm0
	sqrtsd	%xmm0, %xmm0			/* cL */
	movsd	40(%r9), %xmm1
	mulsd	32(%r9), %xmm1
	divsd	0(%r9), %xmm1
	sqrtsd	%xmm1, %xmm1			/* cR */
	movsd	8(%r8), %xmm2			/* uL */
	movsd	8(%r9), %xmm3			/* uR */
	movapd	%xmm2, %xmm4
	subsd	%xmm0, %xmm4			/* uL-cL */
	movapd	%xmm3, %xmm5
	subsd	%xmm1, %xmm5			/* uR-cR */
	minsd	%xmm5, %xmm4
	movsd	%xmm4, SLV(%rbp)		/* SL */
	movapd	%xmm2, %xmm4
	addsd	%xmm0, %xmm4
	movapd	%xmm3, %xmm5
	addsd	%xmm1, %xmm5
	maxsd	%xmm5, %xmm4
	movsd	%xmm4, SRV(%rbp)		/* SR */

	lea	PREVR(%rbp), %r8
	MKSTATE	%r8, UL, FLS, ELV
	lea	LEFTS(%rbp), %r9
	MKSTATE	%r9, UR, FRS, ERV

	/* hybrid HLL branch ? */
	cmpq	$0, ARG_HYB(%rbp)
	je	.Lnohyb
	mov	ARG_SHOCK(%rbp), %rax
	cmpq	$0, (%rax,%r14,8)		/* shock[(f-1)+1] */
	jne	.Lhll
	cmpq	$0, 8(%rax,%r14,8)		/* shock[f+1] */
	jne	.Lhll

/* ---------------- HLLC path --------------------------------------- */
.Lnohyb:
	movsd	SLV(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.LcopyFL			/* SL >= 0 */

	lea	PREVR(%rbp), %r8
	lea	LEFTS(%rbp), %r9
	/* aL = SL-uL , aR = SR-uR */
	movsd	SLV(%rbp), %xmm0
	subsd	8(%r8), %xmm0			/* aL */
	movsd	SRV(%rbp), %xmm1
	subsd	8(%r9), %xmm1			/* aR */
	/* numerator */
	movsd	0(%r9), %xmm2
	mulsd	8(%r9), %xmm2
	mulsd	%xmm1, %xmm2			/* rhoR*uR*aR */
	movsd	0(%r8), %xmm3
	mulsd	8(%r8), %xmm3
	mulsd	%xmm0, %xmm3			/* rhoL*uL*aL */
	subsd	%xmm3, %xmm2
	addsd	32(%r8), %xmm2
	subsd	32(%r9), %xmm2			/* num */
	/* denominator */
	movsd	0(%r9), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	0(%r8), %xmm5
	mulsd	%xmm0, %xmm5			/* rhoL*aL */
	subsd	%xmm5, %xmm4			/* den */
	divsd	%xmm4, %xmm2			/* qs */
	movsd	%xmm2, QSV(%rbp)
	/* ps = rhoL*aL*(qs-uL)+pL */
	movapd	%xmm2, %xmm6
	subsd	8(%r8), %xmm6
	mulsd	%xmm5, %xmm6
	addsd	32(%r8), %xmm6
	movsd	%xmm6, PSV(%rbp)

	xorpd	%xmm7, %xmm7
	comisd	%xmm7, %xmm2
	jae	.LKL				/* qs >= 0 */
	movsd	SRV(%rbp), %xmm0
	comisd	%xmm7, %xmm0
	jae	.LKR				/* SR >= 0 */
	jmp	.LcopyFR

.LKL:
	lea	PREVR(%rbp), %r8		/* K state */
	lea	UL(%rbp), %r9			/* U_K     */
	lea	FLS(%rbp), %r10			/* F_K     */
	movsd	ELV(%rbp), %xmm15		/* E_K     */
	movsd	SLV(%rbp), %xmm14		/* S       */
	jmp	.Lstar
.LKR:
	lea	LEFTS(%rbp), %r8
	lea	UR(%rbp), %r9
	lea	FRS(%rbp), %r10
	movsd	ERV(%rbp), %xmm15
	movsd	SRV(%rbp), %xmm14
.Lstar:
	movsd	QSV(%rbp), %xmm13		/* qs */
	movapd	%xmm14, %xmm12
	subsd	%xmm13, %xmm12			/* d = S-qs */
	movsd	8(%r8), %xmm11			/* uK */
	movapd	%xmm14, %xmm10
	subsd	%xmm11, %xmm10			/* S-uK */
	movsd	0(%r8), %xmm9			/* rhoK */

	movapd	%xmm9, %xmm0
	mulsd	%xmm10, %xmm0
	divsd	%xmm12, %xmm0			/* Us0 */
	movapd	%xmm0, %xmm1
	mulsd	%xmm13, %xmm1			/* Us1 */
	movapd	%xmm9, %xmm2
	mulsd	16(%r8), %xmm2
	mulsd	%xmm10, %xmm2
	divsd	%xmm12, %xmm2			/* Us2 */
	movapd	%xmm9, %xmm3
	mulsd	24(%r8), %xmm3
	mulsd	%xmm10, %xmm3
	divsd	%xmm12, %xmm3			/* Us3 */
	movapd	%xmm15, %xmm4
	mulsd	%xmm10, %xmm4
	divsd	%xmm12, %xmm4
	movsd	PSV(%rbp), %xmm5
	mulsd	%xmm13, %xmm5			/* ps*qs */
	movsd	32(%r8), %xmm6
	mulsd	%xmm11, %xmm6			/* pK*uK */
	subsd	%xmm6, %xmm5
	divsd	%xmm12, %xmm5
	addsd	%xmm5, %xmm4			/* Us4 */

	subsd	0(%r9), %xmm0
	mulsd	%xmm14, %xmm0
	addsd	0(%r10), %xmm0
	movsd	%xmm0, FOUT+0(%rbp)
	subsd	8(%r9), %xmm1
	mulsd	%xmm14, %xmm1
	addsd	8(%r10), %xmm1
	movsd	%xmm1, FOUT+8(%rbp)
	subsd	16(%r9), %xmm2
	mulsd	%xmm14, %xmm2
	addsd	16(%r10), %xmm2
	movsd	%xmm2, FOUT+16(%rbp)
	subsd	24(%r9), %xmm3
	mulsd	%xmm14, %xmm3
	addsd	24(%r10), %xmm3
	movsd	%xmm3, FOUT+24(%rbp)
	subsd	32(%r9), %xmm4
	mulsd	%xmm14, %xmm4
	addsd	32(%r10), %xmm4
	movsd	%xmm4, FOUT+32(%rbp)
	jmp	.Lvisc

/* ---------------- HLL path (hybrid + shock) ----------------------- */
.Lhll:
	movsd	SLV(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.LcopyFL			/* SL > 0 */
	movsd	SRV(%rbp), %xmm0
	comisd	%xmm0, %xmm1
	ja	.LcopyFR			/* SR < 0 */
	movsd	SRV(%rbp), %xmm8		/* SR */
	movsd	SLV(%rbp), %xmm9		/* SL */
	movapd	%xmm8, %xmm10
	mulsd	%xmm9, %xmm10			/* SR*SL */
	movapd	%xmm8, %xmm11
	subsd	%xmm9, %xmm11			/* SR-SL */
	xor	%eax, %eax
.Lhllloop:
	movsd	FLS(%rbp,%rax,8), %xmm0
	mulsd	%xmm8, %xmm0
	movsd	FRS(%rbp,%rax,8), %xmm1
	mulsd	%xmm9, %xmm1
	subsd	%xmm1, %xmm0
	movsd	UR(%rbp,%rax,8), %xmm2
	subsd	UL(%rbp,%rax,8), %xmm2
	mulsd	%xmm10, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm11, %xmm0
	movsd	%xmm0, FOUT(%rbp,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jb	.Lhllloop
	jmp	.Lvisc

.LcopyFL:
	xor	%eax, %eax
.LcpL:
	movsd	FLS(%rbp,%rax,8), %xmm0
	movsd	%xmm0, FOUT(%rbp,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jb	.LcpL
	jmp	.Lvisc

.LcopyFR:
	xor	%eax, %eax
.LcpR:
	movsd	FRS(%rbp,%rax,8), %xmm0
	movsd	%xmm0, FOUT(%rbp,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jb	.LcpR
	jmp	.Lvisc

.Lzeroflux:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, FOUT+0(%rbp)
	movsd	%xmm0, FOUT+8(%rbp)
	movsd	%xmm0, FOUT+16(%rbp)
	movsd	%xmm0, FOUT+24(%rbp)
	movsd	%xmm0, FOUT+32(%rbp)

/* ================================================================== *
 *  step 4 : artificial viscosity and store
 * ================================================================== */
.Lvisc:
	movsd	8(%rbx), %xmm0			/* u_B (cell f)   */
	subsd	-48(%rbx), %xmm0		/* u_B - u_A      */
	xorpd	%xmm1, %xmm1
	subsd	%xmm0, %xmm1			/* -(u_B-u_A)     */
	xorpd	%xmm2, %xmm2
	maxsd	%xmm2, %xmm1
	mulsd	ARG_CVISC(%rbp), %xmm1
	movsd	%xmm1, TMP2(%rbp)		/* nu */

	lea	-56(%rbx), %rax			/* cell f-1 */
	MKC	%rax, CA
	MKC	%rbx, CB

	movsd	TMP2(%rbp), %xmm15		/* nu */
	lea	(%r14,%r14,4), %rax
	shl	$3, %rax			/* 40*f */
	add	ARG_FLUX(%rbp), %rax
	xor	%ecx, %ecx
.Lvloop:
	movsd	CA(%rbp,%rcx,8), %xmm0
	subsd	CB(%rbp,%rcx,8), %xmm0
	mulsd	%xmm15, %xmm0
	addsd	FOUT(%rbp,%rcx,8), %xmm0
	movsd	%xmm0, (%rax,%rcx,8)
	inc	%rcx
	cmp	$5, %rcx
	jb	.Lvloop

/* ---------------- right state becomes next left state ------------- */
.Lsaveprev:
	movsd	RIGHTS+0(%rbp), %xmm0
	movsd	%xmm0, PREVR+0(%rbp)
	movsd	RIGHTS+8(%rbp), %xmm0
	movsd	%xmm0, PREVR+8(%rbp)
	movsd	RIGHTS+16(%rbp), %xmm0
	movsd	%xmm0, PREVR+16(%rbp)
	movsd	RIGHTS+24(%rbp), %xmm0
	movsd	%xmm0, PREVR+24(%rbp)
	movsd	RIGHTS+32(%rbp), %xmm0
	movsd	%xmm0, PREVR+32(%rbp)
	movsd	RIGHTS+40(%rbp), %xmm0
	movsd	%xmm0, PREVR+40(%rbp)
	movsd	RIGHTS+48(%rbp), %xmm0
	movsd	%xmm0, PREVR+48(%rbp)

	add	$56, %rbx
	inc	%r14
	cmp	%r15, %r14
	jle	.Lcell

	add	$1024, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux
	.section	.note.GNU-stack,"",@progbits
