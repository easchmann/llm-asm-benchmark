/*
 * spark_faceflux  --  x86-64 (SysV), GNU as, AT&T syntax, SSE2 only.
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux);
 *
 * n       -> %rdi
 * q       -> %rsi
 * shock   -> %rdx
 * hybrid  -> %rcx
 * flux    -> %r8
 * tiny    -> %xmm0, smalldens -> %xmm1, smallpres -> %xmm2, cvisc -> %xmm3
 */

	/* ---- stack frame layout (offsets from %rbp, all negative) ---- */
	.equ oQB,    -8		/* q + 224  (&Q(0,0))                 */
	.equ oSB,    -16	/* shock                              */
	.equ oFP,    -24	/* flux                               */
	.equ oNN,    -32	/* n                                  */
	.equ oHYB,   -40	/* hybrid                             */
	.equ oTINY,  -48
	.equ oSD,    -56	/* smalldens                          */
	.equ oSP,    -64	/* smallpres                          */
	.equ oCV,    -72	/* cvisc                              */
	.equ oC1312, -80	/* 13.0/12.0                          */
	.equ oCDIF,  -88	/* 0.85-0.75                          */
	.equ oCOEF,  -96	/* flattening coefficient of cell c   */
	.equ oOMC,   -104	/* 1 - coefficient                    */
	.equ oLS,    -168	/* left  face state (7 doubles)       */
	.equ oRS,    -232	/* right face state (7 doubles)       */
	.equ oCR,    -296	/* current cell right recon (7)       */
	.equ oUL,    -336	/* left conserved   (5)               */
	.equ oUR,    -376	/* right conserved  (5)               */
	.equ oFLL,   -416	/* left physical flux  (5)            */
	.equ oFRR,   -456	/* right physical flux (5)            */
	.equ oSLs,   -464
	.equ oSRs,   -472
	.equ oCSL,   -480
	.equ oCSR,   -488
	.equ oQS,    -496
	.equ oPS,    -504
	.equ oFM1,   -512	/* flat(c-1)                          */
	.equ oF0,    -520	/* flat(c)                            */
	.equ oFP1,   -528	/* flat(c+1)                          */
	.equ oT0,    -536	/* scratch                            */

/* ------------------------------------------------------------------ */
/* flattening value of cell j ; %r11 = 56*j , %rsi = &Q(0,0)          */
/* result stored at \A1(%rbp)                                         */
/* ------------------------------------------------------------------ */
	.macro FLAT A1
	movsd	88(%rsi,%r11), %xmm4		/* p[j+1] */
	subsd	-24(%rsi,%r11), %xmm4		/* -p[j-1] */
	andpd	.LCabs(%rip), %xmm4		/* d */
	movsd	144(%rsi,%r11), %xmm5		/* p[j+2] */
	subsd	-80(%rsi,%r11), %xmm5		/* -p[j-2] */
	andpd	.LCabs(%rip), %xmm5
	maxsd	.LC1e99(%rip), %xmm5		/* den */
	movapd	%xmm4, %xmm6
	divsd	%xmm5, %xmm6			/* beta */
	movsd	40(%rsi,%r11), %xmm7		/* gamma */
	mulsd	32(%rsi,%r11), %xmm7		/* gamma*p */
	movapd	%xmm4, %xmm8
	divsd	%xmm7, %xmm8			/* z */
	movsd	.LC085(%rip), %xmm9
	subsd	%xmm6, %xmm9
	divsd	oCDIF(%rbp), %xmm9
	xorpd	%xmm10, %xmm10
	maxsd	%xmm10, %xmm9
	movsd	.LCone(%rip), %xmm11
	minsd	%xmm11, %xmm9			/* a */
	movsd	.LC075(%rip), %xmm12
	subsd	%xmm8, %xmm12
	divsd	.LChalf(%rip), %xmm12
	minsd	%xmm11, %xmm12			/* b */
	maxsd	%xmm12, %xmm9			/* max(a,b) */
	movsd	64(%rsi,%r11), %xmm13		/* u[j+1] */
	cmpltsd	-48(%rsi,%r11), %xmm13		/* u[j+1] < u[j-1] ? */
	andpd	%xmm13, %xmm9
	andnpd	%xmm11, %xmm13
	orpd	%xmm13, %xmm9
	movsd	%xmm9, \A1(%rbp)
	.endm

/* ------------------------------------------------------------------ */
/* one side of the Riemann problem                                     */
/* A1 = state base, A2 = conserved base, A3 = flux base, A4 = cs slot  */
/* ------------------------------------------------------------------ */
	.macro MKSIDE A1, A2, A3, A4
	movsd	\A1+0(%rbp), %xmm0		/* rho */
	movsd	\A1+8(%rbp), %xmm1		/* u   */
	movsd	\A1+16(%rbp), %xmm2		/* v   */
	movsd	\A1+24(%rbp), %xmm3		/* w   */
	movsd	\A1+32(%rbp), %xmm4		/* p   */
	movsd	\A1+40(%rbp), %xmm5		/* gam */
	movsd	\A1+48(%rbp), %xmm6		/* eint*/
	mulsd	%xmm4, %xmm5
	divsd	%xmm0, %xmm5
	sqrtsd	%xmm5, %xmm5
	movsd	%xmm5, \A4(%rbp)		/* sound speed */
	movapd	%xmm1, %xmm7
	mulsd	%xmm7, %xmm7
	movapd	%xmm2, %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7
	movapd	%xmm3, %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7			/* u^2+v^2+w^2 */
	movsd	.LChalf(%rip), %xmm8
	mulsd	%xmm0, %xmm8
	mulsd	%xmm7, %xmm8
	addsd	%xmm6, %xmm8			/* E */
	movsd	%xmm0, \A2+0(%rbp)
	movsd	%xmm8, \A2+32(%rbp)
	movapd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9			/* rho*u */
	movsd	%xmm9, \A2+8(%rbp)
	movsd	%xmm9, \A3+0(%rbp)
	movapd	%xmm0, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	%xmm10, \A2+16(%rbp)
	movapd	%xmm0, %xmm11
	mulsd	%xmm3, %xmm11
	movsd	%xmm11, \A2+24(%rbp)
	movapd	%xmm9, %xmm12
	mulsd	%xmm1, %xmm12
	addsd	%xmm4, %xmm12
	movsd	%xmm12, \A3+8(%rbp)
	movapd	%xmm9, %xmm12
	mulsd	%xmm2, %xmm12
	movsd	%xmm12, \A3+16(%rbp)
	movapd	%xmm9, %xmm12
	mulsd	%xmm3, %xmm12
	movsd	%xmm12, \A3+24(%rbp)
	movapd	%xmm8, %xmm12
	addsd	%xmm4, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	%xmm12, \A3+32(%rbp)
	.endm

/* ------------------------------------------------------------------ */
/* HLLC star flux for one side -> (%r15)                               */
/* A1 = state, A2 = conserved, A3 = flux, A4 = wave speed slot         */
/* ------------------------------------------------------------------ */
	.macro STARFLUX A1, A2, A3, A4
	movsd	\A4(%rbp), %xmm0		/* S */
	movsd	\A1+8(%rbp), %xmm1		/* u */
	movapd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2			/* S-u */
	movapd	%xmm0, %xmm3
	subsd	oQS(%rbp), %xmm3		/* S-qs */
	movapd	%xmm2, %xmm4
	divsd	%xmm3, %xmm4			/* r */
	movsd	\A1+0(%rbp), %xmm5		/* rho */
	movapd	%xmm5, %xmm6
	mulsd	%xmm4, %xmm6			/* rho*r */
	movapd	%xmm6, %xmm7
	mulsd	oQS(%rbp), %xmm7		/* rho*r*qs */
	movsd	\A1+16(%rbp), %xmm8
	mulsd	%xmm5, %xmm8
	mulsd	%xmm4, %xmm8			/* rho*v*r */
	movsd	\A1+24(%rbp), %xmm9
	mulsd	%xmm5, %xmm9
	mulsd	%xmm4, %xmm9			/* rho*w*r */
	movsd	\A2+32(%rbp), %xmm10
	mulsd	%xmm4, %xmm10			/* E*r */
	movsd	oPS(%rbp), %xmm11
	mulsd	oQS(%rbp), %xmm11		/* ps*qs */
	movsd	\A1+32(%rbp), %xmm12
	mulsd	%xmm1, %xmm12			/* p*u */
	subsd	%xmm12, %xmm11
	divsd	%xmm3, %xmm11
	addsd	%xmm11, %xmm10			/* star energy */
	subsd	\A2+0(%rbp), %xmm6
	mulsd	%xmm0, %xmm6
	addsd	\A3+0(%rbp), %xmm6
	movsd	%xmm6, 0(%r15)
	subsd	\A2+8(%rbp), %xmm7
	mulsd	%xmm0, %xmm7
	addsd	\A3+8(%rbp), %xmm7
	movsd	%xmm7, 8(%r15)
	subsd	\A2+16(%rbp), %xmm8
	mulsd	%xmm0, %xmm8
	addsd	\A3+16(%rbp), %xmm8
	movsd	%xmm8, 16(%r15)
	subsd	\A2+24(%rbp), %xmm9
	mulsd	%xmm0, %xmm9
	addsd	\A3+24(%rbp), %xmm9
	movsd	%xmm9, 24(%r15)
	subsd	\A2+32(%rbp), %xmm10
	mulsd	%xmm0, %xmm10
	addsd	\A3+32(%rbp), %xmm10
	movsd	%xmm10, 32(%r15)
	.endm

/* ------------------------------------------------------------------ */
	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rbp
	mov	%rsp, %rbp
	sub	$584, %rsp

	movq	%rdi, oNN(%rbp)
	lea	224(%rsi), %rsi			/* &Q(0,0) */
	movq	%rsi, oQB(%rbp)
	movq	%rdx, oSB(%rbp)
	movq	%rcx, oHYB(%rbp)
	movq	%r8, oFP(%rbp)
	movsd	%xmm0, oTINY(%rbp)
	movsd	%xmm1, oSD(%rbp)
	movsd	%xmm2, oSP(%rbp)
	movsd	%xmm3, oCV(%rbp)

	movsd	.LC13(%rip), %xmm4
	divsd	.LC12(%rip), %xmm4
	movsd	%xmm4, oC1312(%rbp)		/* 13/12 */
	movsd	.LC085(%rip), %xmm4
	subsd	.LC075(%rip), %xmm4
	movsd	%xmm4, oCDIF(%rbp)		/* 0.85-0.75 */

	/* ---- prime the flattening pipeline: flat(-2),flat(-1),flat(0) ---- */
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, oFM1(%rbp)
	movsd	%xmm0, oF0(%rbp)
	movsd	%xmm0, oFP1(%rbp)
	movq	$-112, %r11
	movq	$3, %r13
.Lpre:
	FLAT	oT0
	movsd	oF0(%rbp), %xmm0
	movsd	%xmm0, oFM1(%rbp)
	movsd	oFP1(%rbp), %xmm0
	movsd	%xmm0, oF0(%rbp)
	movsd	oT0(%rbp), %xmm0
	movsd	%xmm0, oFP1(%rbp)
	add	$56, %r11
	dec	%r13
	jnz	.Lpre

	/* ---- main loop over cells c = -1 .. n ---- */
	movq	$-1, %rbx			/* c */
	movq	$-56, %rax			/* 56*c */
	movq	oFP(%rbp), %r15
	sub	$40, %r15			/* flux + 40*c */

.Lcell:
	/* flattening coefficient */
	movsd	oFM1(%rbp), %xmm0
	minsd	oF0(%rbp), %xmm0
	minsd	oFP1(%rbp), %xmm0
	movsd	%xmm0, oCOEF(%rbp)
	movsd	.LCone(%rip), %xmm1
	subsd	%xmm0, %xmm1
	movsd	%xmm1, oOMC(%rbp)

	movq	oQB(%rbp), %r14
	add	%rax, %r14			/* &Q(c,0) */

	/* ---- reconstruction, variable by variable ---- */
	xor	%r12, %r12
.Lvar:
	movsd	-112(%r14,%r12), %xmm0		/* s0 */
	movsd	-56(%r14,%r12), %xmm1		/* s1 */
	movsd	0(%r14,%r12), %xmm2		/* s2 */
	movsd	56(%r14,%r12), %xmm3		/* s3 */
	movsd	112(%r14,%r12), %xmm4		/* s4 */

	/* b1 */
	movapd	%xmm1, %xmm8
	addsd	%xmm8, %xmm8
	movapd	%xmm0, %xmm5
	subsd	%xmm8, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	oC1312(%rbp), %xmm5
	movapd	%xmm1, %xmm9
	mulsd	.LCfour(%rip), %xmm9
	movapd	%xmm0, %xmm10
	subsd	%xmm9, %xmm10
	movapd	%xmm2, %xmm11
	mulsd	.LCthree(%rip), %xmm11
	addsd	%xmm11, %xmm10
	mulsd	%xmm10, %xmm10
	mulsd	.LCquarter(%rip), %xmm10
	addsd	%xmm10, %xmm5			/* b1 */

	/* b2 */
	movapd	%xmm2, %xmm8
	addsd	%xmm8, %xmm8
	movapd	%xmm1, %xmm6
	subsd	%xmm8, %xmm6
	addsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	oC1312(%rbp), %xmm6
	movapd	%xmm1, %xmm9
	subsd	%xmm3, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	.LCquarter(%rip), %xmm9
	addsd	%xmm9, %xmm6			/* b2 */

	/* b3 */
	movapd	%xmm3, %xmm8
	addsd	%xmm8, %xmm8
	movapd	%xmm2, %xmm7
	subsd	%xmm8, %xmm7
	addsd	%xmm4, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	oC1312(%rbp), %xmm7
	movapd	%xmm2, %xmm9
	mulsd	.LCthree(%rip), %xmm9
	movapd	%xmm3, %xmm10
	mulsd	.LCfour(%rip), %xmm10
	subsd	%xmm10, %xmm9
	addsd	%xmm4, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	.LCquarter(%rip), %xmm9
	addsd	%xmm9, %xmm7			/* b3 */

	/* tau and the c_k */
	movapd	%xmm5, %xmm8
	subsd	%xmm7, %xmm8
	andpd	.LCabs(%rip), %xmm8		/* tau */
	movsd	.LCeps36(%rip), %xmm9
	movsd	.LCone(%rip), %xmm10
	addsd	%xmm9, %xmm5
	movapd	%xmm8, %xmm11
	divsd	%xmm5, %xmm11
	addsd	%xmm10, %xmm11
	movapd	%xmm11, %xmm5			/* c1 */
	addsd	%xmm9, %xmm6
	movapd	%xmm8, %xmm11
	divsd	%xmm6, %xmm11
	addsd	%xmm10, %xmm11
	movapd	%xmm11, %xmm6			/* c2 */
	addsd	%xmm9, %xmm7
	movapd	%xmm8, %xmm11
	divsd	%xmm7, %xmm11
	addsd	%xmm10, %xmm11
	movapd	%xmm11, %xmm7			/* c3 */

	/* ---- right face value ---- */
	movapd	%xmm5, %xmm8
	mulsd	.LCp1(%rip), %xmm8		/* w1 */
	movapd	%xmm6, %xmm9
	mulsd	.LCp6(%rip), %xmm9		/* w2 */
	movapd	%xmm7, %xmm10
	mulsd	.LCp3(%rip), %xmm10		/* w3 */
	movapd	%xmm8, %xmm15
	addsd	%xmm9, %xmm15
	addsd	%xmm10, %xmm15			/* wsum */

	movapd	%xmm0, %xmm11
	addsd	%xmm11, %xmm11
	movapd	%xmm1, %xmm12
	mulsd	.LCseven(%rip), %xmm12
	subsd	%xmm12, %xmm11
	movapd	%xmm2, %xmm12
	mulsd	.LCeleven(%rip), %xmm12
	addsd	%xmm12, %xmm11
	divsd	.LCsix(%rip), %xmm11
	mulsd	%xmm8, %xmm11
	movapd	%xmm11, %xmm14

	movapd	%xmm1, %xmm11
	xorpd	.LCsign(%rip), %xmm11
	movapd	%xmm2, %xmm12
	mulsd	.LCfive(%rip), %xmm12
	addsd	%xmm12, %xmm11
	movapd	%xmm3, %xmm12
	addsd	%xmm12, %xmm12
	addsd	%xmm12, %xmm11
	divsd	.LCsix(%rip), %xmm11
	mulsd	%xmm9, %xmm11
	addsd	%xmm11, %xmm14

	movapd	%xmm2, %xmm11
	addsd	%xmm11, %xmm11
	movapd	%xmm3, %xmm12
	mulsd	.LCfive(%rip), %xmm12
	addsd	%xmm12, %xmm11
	subsd	%xmm4, %xmm11
	divsd	.LCsix(%rip), %xmm11
	mulsd	%xmm10, %xmm11
	addsd	%xmm11, %xmm14
	divsd	%xmm15, %xmm14
	movsd	%xmm14, oT0(%rbp)		/* raw right */

	/* ---- left face value ---- */
	movapd	%xmm5, %xmm8
	mulsd	.LCp3(%rip), %xmm8		/* v1 */
	movapd	%xmm6, %xmm9
	mulsd	.LCp6(%rip), %xmm9		/* v2 */
	movapd	%xmm7, %xmm10
	mulsd	.LCp1(%rip), %xmm10		/* v3 */
	movapd	%xmm8, %xmm15
	addsd	%xmm9, %xmm15
	addsd	%xmm10, %xmm15

	movapd	%xmm0, %xmm11
	xorpd	.LCsign(%rip), %xmm11
	movapd	%xmm1, %xmm12
	mulsd	.LCfive(%rip), %xmm12
	addsd	%xmm12, %xmm11
	movapd	%xmm2, %xmm12
	addsd	%xmm12, %xmm12
	addsd	%xmm12, %xmm11
	divsd	.LCsix(%rip), %xmm11
	mulsd	%xmm8, %xmm11
	movapd	%xmm11, %xmm13

	movapd	%xmm1, %xmm11
	addsd	%xmm11, %xmm11
	movapd	%xmm2, %xmm12
	mulsd	.LCfive(%rip), %xmm12
	addsd	%xmm12, %xmm11
	subsd	%xmm3, %xmm11
	divsd	.LCsix(%rip), %xmm11
	mulsd	%xmm9, %xmm11
	addsd	%xmm11, %xmm13

	movapd	%xmm2, %xmm11
	mulsd	.LCeleven(%rip), %xmm11
	movapd	%xmm3, %xmm12
	mulsd	.LCseven(%rip), %xmm12
	subsd	%xmm12, %xmm11
	movapd	%xmm4, %xmm12
	addsd	%xmm12, %xmm12
	addsd	%xmm12, %xmm11
	divsd	.LCsix(%rip), %xmm11
	mulsd	%xmm10, %xmm11
	addsd	%xmm11, %xmm13
	divsd	%xmm15, %xmm13			/* raw left */

	/* ---- blend with the cell value ---- */
	movsd	oCOEF(%rbp), %xmm5
	movsd	oOMC(%rbp), %xmm6
	movapd	%xmm2, %xmm7
	mulsd	%xmm6, %xmm7			/* (1-coef)*s2 */
	mulsd	%xmm5, %xmm13
	addsd	%xmm7, %xmm13			/* left  */
	movsd	oT0(%rbp), %xmm14
	mulsd	%xmm5, %xmm14
	addsd	%xmm7, %xmm14			/* right */

	/* ---- monotonicity check ---- */
	movapd	%xmm14, %xmm8
	subsd	%xmm2, %xmm8
	movapd	%xmm2, %xmm9
	subsd	%xmm13, %xmm9
	mulsd	%xmm9, %xmm8
	xorpd	%xmm10, %xmm10
	comisd	%xmm10, %xmm8
	ja	1f
	movapd	%xmm2, %xmm13
	movapd	%xmm2, %xmm14
1:
	movsd	%xmm13, oRS(%rbp,%r12)		/* cell c left  state */
	movsd	%xmm14, oCR(%rbp,%r12)		/* cell c right state */

	add	$8, %r12
	cmp	$56, %r12
	jne	.Lvar

	/* ---- floors on density and pressure ---- */
	movsd	oSD(%rbp), %xmm0
	movsd	oRS+0(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, oRS+0(%rbp)
	movsd	oCR+0(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, oCR+0(%rbp)
	movsd	oSP(%rbp), %xmm0
	movsd	oRS+32(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, oRS+32(%rbp)
	movsd	oCR+32(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, oCR+32(%rbp)

	cmpq	$0, %rbx
	jl	.Lshift				/* no face for c = -1 */

	/* ---------------- step 3: Riemann solver ---------------- */
	movsd	oTINY(%rbp), %xmm15
	xorpd	%xmm14, %xmm14
	movsd	oLS+0(%rbp), %xmm0
	comisd	%xmm14, %xmm0
	jbe	11f
	comisd	%xmm15, %xmm0
	jb	.Lzero
11:
	movsd	oRS+0(%rbp), %xmm0
	comisd	%xmm14, %xmm0
	jbe	12f
	comisd	%xmm15, %xmm0
	jb	.Lzero
12:
	movsd	oLS+32(%rbp), %xmm0
	comisd	%xmm14, %xmm0
	jbe	13f
	comisd	%xmm15, %xmm0
	jb	.Lzero
13:
	movsd	oRS+32(%rbp), %xmm0
	comisd	%xmm14, %xmm0
	jbe	14f
	comisd	%xmm15, %xmm0
	jb	.Lzero
14:
	MKSIDE	oLS, oUL, oFLL, oCSL
	MKSIDE	oRS, oUR, oFRR, oCSR

	movsd	oLS+8(%rbp), %xmm0
	subsd	oCSL(%rbp), %xmm0
	movsd	oRS+8(%rbp), %xmm1
	subsd	oCSR(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, oSLs(%rbp)		/* SL */
	movsd	oLS+8(%rbp), %xmm0
	addsd	oCSL(%rbp), %xmm0
	movsd	oRS+8(%rbp), %xmm1
	addsd	oCSR(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, oSRs(%rbp)		/* SR */

	cmpq	$0, oHYB(%rbp)
	je	.Lhllc
	movq	oSB(%rbp), %r9
	cmpq	$0, (%r9,%rbx,8)		/* shock of cell f-1 */
	jne	.Lhll
	cmpq	$0, 8(%r9,%rbx,8)		/* shock of cell f   */
	jne	.Lhll
	jmp	.Lhllc

/* ---------------- plain HLL ---------------- */
.Lhll:
	xorpd	%xmm14, %xmm14
	movsd	oSLs(%rbp), %xmm0
	comisd	%xmm14, %xmm0
	ja	.LcopyFL
	movsd	oSRs(%rbp), %xmm0
	comisd	%xmm14, %xmm0
	jb	.LcopyFR
	xor	%r13, %r13
.Lhllavg:
	movsd	oSRs(%rbp), %xmm0
	mulsd	oFLL(%rbp,%r13), %xmm0
	movsd	oSLs(%rbp), %xmm1
	mulsd	oFRR(%rbp,%r13), %xmm1
	subsd	%xmm1, %xmm0
	movsd	oUR(%rbp,%r13), %xmm2
	subsd	oUL(%rbp,%r13), %xmm2
	movsd	oSRs(%rbp), %xmm3
	mulsd	oSLs(%rbp), %xmm3
	mulsd	%xmm2, %xmm3
	addsd	%xmm3, %xmm0
	movsd	oSRs(%rbp), %xmm4
	subsd	oSLs(%rbp), %xmm4
	divsd	%xmm4, %xmm0
	movsd	%xmm0, (%r15,%r13)
	add	$8, %r13
	cmp	$40, %r13
	jne	.Lhllavg
	jmp	.Lvisc

/* ---------------- HLLC ---------------- */
.Lhllc:
	xorpd	%xmm14, %xmm14
	movsd	oSLs(%rbp), %xmm0
	comisd	%xmm14, %xmm0
	jae	.LcopyFL

	movsd	oSRs(%rbp), %xmm0
	subsd	oRS+8(%rbp), %xmm0		/* SR-uR */
	movsd	oSLs(%rbp), %xmm1
	subsd	oLS+8(%rbp), %xmm1		/* SL-uL */
	movsd	oRS+0(%rbp), %xmm2
	mulsd	%xmm0, %xmm2			/* rhoR*(SR-uR) */
	movsd	oLS+0(%rbp), %xmm3
	mulsd	%xmm1, %xmm3			/* rhoL*(SL-uL) */
	movapd	%xmm2, %xmm4
	subsd	%xmm3, %xmm4			/* denominator */
	movsd	oRS+0(%rbp), %xmm5
	mulsd	oRS+8(%rbp), %xmm5
	mulsd	%xmm0, %xmm5
	movsd	oLS+0(%rbp), %xmm6
	mulsd	oLS+8(%rbp), %xmm6
	mulsd	%xmm1, %xmm6
	subsd	%xmm6, %xmm5
	addsd	oLS+32(%rbp), %xmm5
	subsd	oRS+32(%rbp), %xmm5
	divsd	%xmm4, %xmm5			/* qs */
	movsd	%xmm5, oQS(%rbp)
	movapd	%xmm5, %xmm7
	subsd	oLS+8(%rbp), %xmm7		/* qs-uL */
	mulsd	%xmm3, %xmm7
	addsd	oLS+32(%rbp), %xmm7		/* ps */
	movsd	%xmm7, oPS(%rbp)

	xorpd	%xmm14, %xmm14
	movsd	oQS(%rbp), %xmm0
	comisd	%xmm14, %xmm0
	jae	.LstarL
	movsd	oSRs(%rbp), %xmm0
	comisd	%xmm14, %xmm0
	jb	.LcopyFR
	STARFLUX oRS, oUR, oFRR, oSRs
	jmp	.Lvisc
.LstarL:
	STARFLUX oLS, oUL, oFLL, oSLs
	jmp	.Lvisc

.LcopyFL:
	movsd	oFLL+0(%rbp), %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	oFLL+8(%rbp), %xmm0
	movsd	%xmm0, 8(%r15)
	movsd	oFLL+16(%rbp), %xmm0
	movsd	%xmm0, 16(%r15)
	movsd	oFLL+24(%rbp), %xmm0
	movsd	%xmm0, 24(%r15)
	movsd	oFLL+32(%rbp), %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Lvisc

.LcopyFR:
	movsd	oFRR+0(%rbp), %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	oFRR+8(%rbp), %xmm0
	movsd	%xmm0, 8(%r15)
	movsd	oFRR+16(%rbp), %xmm0
	movsd	%xmm0, 16(%r15)
	movsd	oFRR+24(%rbp), %xmm0
	movsd	%xmm0, 24(%r15)
	movsd	oFRR+32(%rbp), %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Lvisc

.Lzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	%xmm0, 8(%r15)
	movsd	%xmm0, 16(%r15)
	movsd	%xmm0, 24(%r15)
	movsd	%xmm0, 32(%r15)

/* ---------------- step 4: artificial viscosity ---------------- */
.Lvisc:
	movsd	-48(%r14), %xmm0		/* uA */
	subsd	8(%r14), %xmm0			/* uA-uB */
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	oCV(%rbp), %xmm0		/* nu */
	movsd	-56(%r14), %xmm2		/* rhoA */
	movsd	0(%r14), %xmm3			/* rhoB */

	movapd	%xmm2, %xmm4
	subsd	%xmm3, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	0(%r15), %xmm4
	movsd	%xmm4, 0(%r15)

	movapd	%xmm2, %xmm4
	mulsd	-48(%r14), %xmm4
	movapd	%xmm3, %xmm5
	mulsd	8(%r14), %xmm5
	subsd	%xmm5, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	8(%r15), %xmm4
	movsd	%xmm4, 8(%r15)

	movapd	%xmm2, %xmm4
	mulsd	-40(%r14), %xmm4
	movapd	%xmm3, %xmm5
	mulsd	16(%r14), %xmm5
	subsd	%xmm5, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	16(%r15), %xmm4
	movsd	%xmm4, 16(%r15)

	movapd	%xmm2, %xmm4
	mulsd	-32(%r14), %xmm4
	movapd	%xmm3, %xmm5
	mulsd	24(%r14), %xmm5
	subsd	%xmm5, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	24(%r15), %xmm4
	movsd	%xmm4, 24(%r15)

	movsd	-48(%r14), %xmm6
	mulsd	%xmm6, %xmm6
	movsd	-40(%r14), %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	movsd	-32(%r14), %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	mulsd	%xmm2, %xmm6
	mulsd	.LChalf(%rip), %xmm6
	addsd	-8(%r14), %xmm6			/* EA */
	movsd	8(%r14), %xmm8
	mulsd	%xmm8, %xmm8
	movsd	16(%r14), %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm8
	movsd	24(%r14), %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm8
	mulsd	%xmm3, %xmm8
	mulsd	.LChalf(%rip), %xmm8
	addsd	48(%r14), %xmm8			/* EB */
	subsd	%xmm8, %xmm6
	mulsd	%xmm0, %xmm6
	addsd	32(%r15), %xmm6
	movsd	%xmm6, 32(%r15)

/* ---------------- advance ---------------- */
.Lshift:
	xor	%r12, %r12
3:
	movsd	oCR(%rbp,%r12), %xmm0
	movsd	%xmm0, oLS(%rbp,%r12)
	add	$8, %r12
	cmp	$56, %r12
	jne	3b

	movq	oNN(%rbp), %rcx
	cmp	%rcx, %rbx
	jge	.Ldone

	movsd	oF0(%rbp), %xmm0
	movsd	%xmm0, oFM1(%rbp)
	movsd	oFP1(%rbp), %xmm0
	movsd	%xmm0, oF0(%rbp)
	lea	112(%rax), %r11			/* 56*(c+2) */
	FLAT	oFP1

	inc	%rbx
	add	$56, %rax
	add	$40, %r15
	jmp	.Lcell

.Ldone:
	mov	%rbp, %rsp
	pop	%rbp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	ret
	.size	spark_faceflux, .-spark_faceflux

/* ------------------------------------------------------------------ */
	.section .rodata
	.align	16
.LCabs:		.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.align	16
.LCsign:	.quad	0x8000000000000000, 0x0000000000000000
	.align	8
.LCone:		.quad	0x3ff0000000000000	/* 1.0  */
.LChalf:	.quad	0x3fe0000000000000	/* 0.5  */
.LCquarter:	.quad	0x3fd0000000000000	/* 0.25 */
.LCthree:	.quad	0x4008000000000000	/* 3.0  */
.LCfour:	.quad	0x4010000000000000	/* 4.0  */
.LCfive:	.quad	0x4014000000000000	/* 5.0  */
.LCsix:		.quad	0x4018000000000000	/* 6.0  */
.LCseven:	.quad	0x401c000000000000	/* 7.0  */
.LCeleven:	.quad	0x4026000000000000	/* 11.0 */
.LC12:		.quad	0x4028000000000000	/* 12.0 */
.LC13:		.quad	0x402a000000000000	/* 13.0 */
.LC075:		.quad	0x3fe8000000000000	/* 0.75 */
.LC085:		.quad	0x3feb333333333333	/* 0.85 */
.LCp1:		.quad	0x3fb999999999999a	/* 0.1  */
.LCp3:		.quad	0x3fd3333333333333	/* 0.3  */
.LCp6:		.quad	0x3fe3333333333333	/* 0.6  */
.LCeps36:	.double	1e-36
.LC1e99:	.double	1e-99
	.section	.note.GNU-stack,"",@progbits
