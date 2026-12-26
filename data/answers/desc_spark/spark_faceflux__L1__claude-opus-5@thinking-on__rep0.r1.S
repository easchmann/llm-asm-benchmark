/* spark_faceflux: WENO5 reconstruction + HLL/HLLC Riemann flux + artificial viscosity
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 *   rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
 *   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 *
 * x86-64 System V, GNU as, AT&T syntax, SSE2/AVX only (no AVX-512).
 */

	.text

/* ---------------- stack frame offsets (relative to %rsp) ---------------- */
	.set oLEFT,    0	/* left[7]  of current cell          */
	.set oRIGHT,  56	/* right[7] of current cell          */
	.set oPREV,  112	/* right[7] of previous cell (= L)   */
	.set oFL,    168	/* F_L[5]                            */
	.set oFR,    208	/* F_R[5]                            */
	.set oUL,    248	/* U_L[5]  (also reused as C_A)      */
	.set oUR,    288	/* U_R[5]  (also reused as C_B)      */
	.set oFO,    328	/* F out[5]                          */
	.set oFLAT,  368
	.set oTINY,  376
	.set oSMDN,  384
	.set oSMPR,  392
	.set oCVIS,  400
	.set oHYB,   408
	.set oEL,    416
	.set oER,    424
	.set oCL,    432
	.set oCR,    440
	.set oSL,    448
	.set oSR,    456
	.set oQS,    464
	.set oPS,    472
	.set oS,     480
	.set oD01,   488	/* 0.85 - 0.75 */
	.set oC1312, 496	/* 13.0 / 12.0 */

/* ---- compute c, E, U, F for one side. clobbers xmm0-xmm11 ---- */
	.macro	CALCSIDE SRC, UO, FO, EO, CO
	vmovsd	\SRC+0(%rsp), %xmm0		/* rho */
	vmovsd	\SRC+8(%rsp), %xmm1		/* u   */
	vmovsd	\SRC+16(%rsp), %xmm2		/* v   */
	vmovsd	\SRC+24(%rsp), %xmm3		/* w   */
	vmovsd	\SRC+32(%rsp), %xmm4		/* p   */
	vmovsd	\SRC+40(%rsp), %xmm5		/* g   */
	vmovsd	\SRC+48(%rsp), %xmm6		/* re  */
	vmulsd	%xmm4, %xmm5, %xmm7
	vdivsd	%xmm0, %xmm7, %xmm7
	vsqrtsd	%xmm7, %xmm7, %xmm7		/* c = sqrt(g*p/rho) */
	vmovsd	%xmm7, \CO(%rsp)
	vmulsd	%xmm1, %xmm1, %xmm8
	vmulsd	%xmm2, %xmm2, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm3, %xmm3, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8		/* u^2+v^2+w^2 */
	vmulsd	.LC_half(%rip), %xmm0, %xmm9
	vmulsd	%xmm8, %xmm9, %xmm9
	vaddsd	%xmm6, %xmm9, %xmm9		/* E */
	vmovsd	%xmm9, \EO(%rsp)
	vmovsd	%xmm0, \UO+0(%rsp)
	vmulsd	%xmm1, %xmm0, %xmm10		/* rho*u */
	vmovsd	%xmm10, \UO+8(%rsp)
	vmulsd	%xmm2, %xmm0, %xmm11
	vmovsd	%xmm11, \UO+16(%rsp)
	vmulsd	%xmm3, %xmm0, %xmm11
	vmovsd	%xmm11, \UO+24(%rsp)
	vmovsd	%xmm9, \UO+32(%rsp)
	vmovsd	%xmm10, \FO+0(%rsp)
	vmulsd	%xmm1, %xmm10, %xmm11
	vaddsd	%xmm4, %xmm11, %xmm11
	vmovsd	%xmm11, \FO+8(%rsp)
	vmulsd	%xmm2, %xmm10, %xmm11
	vmovsd	%xmm11, \FO+16(%rsp)
	vmulsd	%xmm3, %xmm10, %xmm11
	vmovsd	%xmm11, \FO+24(%rsp)
	vaddsd	%xmm4, %xmm9, %xmm11
	vmulsd	%xmm1, %xmm11, %xmm11
	vmovsd	%xmm11, \FO+32(%rsp)
	.endm

/* ---- viscosity vector C_X of a q cell at REG -> DST(%rsp).  xmm4-xmm11 ---- */
	.macro	CVEC REG, DST
	vmovsd	0(\REG), %xmm4			/* rho */
	vmovsd	8(\REG), %xmm5			/* u   */
	vmovsd	16(\REG), %xmm6			/* v   */
	vmovsd	24(\REG), %xmm7			/* w   */
	vmovsd	48(\REG), %xmm8			/* re  */
	vmulsd	%xmm5, %xmm5, %xmm9
	vmulsd	%xmm6, %xmm6, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vmulsd	%xmm7, %xmm7, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vmulsd	.LC_half(%rip), %xmm4, %xmm10
	vmulsd	%xmm9, %xmm10, %xmm10
	vaddsd	%xmm8, %xmm10, %xmm10
	vmovsd	%xmm4, \DST+0(%rsp)
	vmulsd	%xmm5, %xmm4, %xmm11
	vmovsd	%xmm11, \DST+8(%rsp)
	vmulsd	%xmm6, %xmm4, %xmm11
	vmovsd	%xmm11, \DST+16(%rsp)
	vmulsd	%xmm7, %xmm4, %xmm11
	vmovsd	%xmm11, \DST+24(%rsp)
	vmovsd	%xmm10, \DST+32(%rsp)
	.endm

/* ---- "value > 0 && value < tiny" -> jump to .Lzeroflux (xmm0=tiny,xmm1=0) ---- */
	.macro	TINYCHK VAL
	vmovsd	\VAL(%rsp), %xmm2
	vucomisd %xmm1, %xmm2
	jbe	1f
	vucomisd %xmm0, %xmm2
	jb	.Lzeroflux
1:
	.endm

	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$504, %rsp

	leaq	224(%rsi), %r12			/* qbase: cell i at qbase + i*56 */
	movq	%rdx, %r13			/* shock */
	movq	%r8, %r14			/* flux  */
	movq	%rdi, %r15			/* n     */
	movq	%rcx, oHYB(%rsp)
	vmovsd	%xmm0, oTINY(%rsp)
	vmovsd	%xmm1, oSMDN(%rsp)
	vmovsd	%xmm2, oSMPR(%rsp)
	vmovsd	%xmm3, oCVIS(%rsp)

	vmovsd	.LC_085(%rip), %xmm4
	vsubsd	.LC_075(%rip), %xmm4, %xmm4
	vmovsd	%xmm4, oD01(%rsp)
	vmovsd	.LC_13(%rip), %xmm4
	vdivsd	.LC_12(%rip), %xmm4, %xmm4
	vmovsd	%xmm4, oC1312(%rsp)

	movq	$-1, %rbx			/* c = -1 */

/* ============================ cell loop ============================ */
.Lcell:

/* ------------------- step 1: flattening coefficient ------------------- */
	vmovsd	.LC_one(%rip), %xmm11		/* m = 1 */
	leaq	-1(%rbx), %rax			/* j = c-1 */
	movl	$3, %r9d
.Lflat_j:
	imulq	$56, %rax, %r10
	addq	%r12, %r10			/* &cell j */
	vmovsd	88(%r10), %xmm0			/* p[j+1] */
	vsubsd	-24(%r10), %xmm0, %xmm0		/* - p[j-1] */
	vandpd	.LC_abs(%rip), %xmm0, %xmm0	/* d1 */
	vmovsd	144(%r10), %xmm1		/* p[j+2] */
	vsubsd	-80(%r10), %xmm1, %xmm1		/* - p[j-2] */
	vandpd	.LC_abs(%rip), %xmm1, %xmm1	/* d2 */
	vmaxsd	.LC_e99(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* beta */
	vmovsd	40(%r10), %xmm3			/* gamma[j] */
	vmulsd	32(%r10), %xmm3, %xmm3		/* * p[j] */
	vdivsd	%xmm3, %xmm0, %xmm3		/* z */
	vmovsd	.LC_one(%rip), %xmm4		/* g = 1 (else branch) */
	vmovsd	64(%r10), %xmm5			/* u[j+1] */
	vmovsd	-48(%r10), %xmm6		/* u[j-1] */
	vucomisd %xmm6, %xmm5
	jae	.Lflat_min			/* u[j+1] >= u[j-1] -> g = 1 */
	vmovsd	.LC_085(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vdivsd	oD01(%rsp), %xmm4, %xmm4
	vminsd	.LC_one(%rip), %xmm4, %xmm4
	vmaxsd	.LC_zero(%rip), %xmm4, %xmm4	/* g */
	vmovsd	.LC_075(%rip), %xmm7
	vsubsd	%xmm3, %xmm7, %xmm7
	vdivsd	.LC_half(%rip), %xmm7, %xmm7	/* /(0.75-0.25) */
	vminsd	.LC_one(%rip), %xmm7, %xmm7
	vmaxsd	%xmm7, %xmm4, %xmm4
.Lflat_min:
	vminsd	%xmm4, %xmm11, %xmm11
	incq	%rax
	decl	%r9d
	jnz	.Lflat_j
	vmovsd	%xmm11, oFLAT(%rsp)

/* ------------------- step 2: WENO5 face states ------------------- */
	leaq	-2(%rbx), %rax
	imulq	$56, %rax, %r10
	addq	%r12, %r10			/* &cell c-2 */
	xorl	%r9d, %r9d			/* byte offset of variable k */
.Lweno:
	vmovsd	(%r10,%r9,1), %xmm0		/* s0 */
	vmovsd	56(%r10,%r9,1), %xmm1		/* s1 */
	vmovsd	112(%r10,%r9,1), %xmm2		/* s2 */
	vmovsd	168(%r10,%r9,1), %xmm3		/* s3 */
	vmovsd	224(%r10,%r9,1), %xmm4		/* s4 */

	/* b1 */
	vaddsd	%xmm1, %xmm1, %xmm5
	vsubsd	%xmm5, %xmm0, %xmm5
	vaddsd	%xmm2, %xmm5, %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	oC1312(%rsp), %xmm5, %xmm7
	vmulsd	.LC_four(%rip), %xmm1, %xmm6
	vsubsd	%xmm6, %xmm0, %xmm6
	vmovsd	.LC_three(%rip), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vaddsd	%xmm5, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LC_quarter(%rip), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm7, %xmm7		/* b1 */

	/* b2 */
	vaddsd	%xmm2, %xmm2, %xmm5
	vsubsd	%xmm5, %xmm1, %xmm5
	vaddsd	%xmm3, %xmm5, %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	oC1312(%rsp), %xmm5, %xmm8
	vsubsd	%xmm3, %xmm1, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LC_quarter(%rip), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm8, %xmm8		/* b2 */

	/* b3 */
	vaddsd	%xmm3, %xmm3, %xmm5
	vsubsd	%xmm5, %xmm2, %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	oC1312(%rsp), %xmm5, %xmm9
	vmovsd	.LC_three(%rip), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5		/* 3*s2 */
	vmulsd	.LC_four(%rip), %xmm3, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm6		/* 3*s2-4*s3 */
	vaddsd	%xmm4, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LC_quarter(%rip), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm9, %xmm9		/* b3 */

	/* tau, c1..c3 */
	vsubsd	%xmm9, %xmm7, %xmm5
	vandpd	.LC_abs(%rip), %xmm5, %xmm5	/* tau */
	vaddsd	.LC_e36(%rip), %xmm7, %xmm6
	vdivsd	%xmm6, %xmm5, %xmm7
	vaddsd	.LC_one(%rip), %xmm7, %xmm7	/* c1 */
	vaddsd	.LC_e36(%rip), %xmm8, %xmm6
	vdivsd	%xmm6, %xmm5, %xmm8
	vaddsd	.LC_one(%rip), %xmm8, %xmm8	/* c2 */
	vaddsd	.LC_e36(%rip), %xmm9, %xmm6
	vdivsd	%xmm6, %xmm5, %xmm9
	vaddsd	.LC_one(%rip), %xmm9, %xmm9	/* c3 */

	/* ---------------- right-biased value ---------------- */
	vmulsd	.LC_p1(%rip), %xmm7, %xmm10
	vmulsd	.LC_p6(%rip), %xmm8, %xmm11
	vmulsd	.LC_p3(%rip), %xmm9, %xmm12
	vaddsd	%xmm11, %xmm10, %xmm13
	vaddsd	%xmm12, %xmm13, %xmm13
	vdivsd	%xmm13, %xmm10, %xmm10		/* w1 */
	vdivsd	%xmm13, %xmm11, %xmm11		/* w2 */
	vdivsd	%xmm13, %xmm12, %xmm12		/* w3 */
	/* (2*s0 - 7*s1 + 11*s2)/6 */
	vaddsd	%xmm0, %xmm0, %xmm5
	vmovsd	.LC_seven(%rip), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	.LC_eleven(%rip), %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm10, %xmm5, %xmm5
	vdivsd	.LC_six(%rip), %xmm5, %xmm14
	/* (-s1 + 5*s2 + 2*s3)/6 */
	vmovsd	.LC_five(%rip), %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vsubsd	%xmm1, %xmm6, %xmm5
	vaddsd	%xmm3, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm11, %xmm5, %xmm5
	vdivsd	.LC_six(%rip), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm14, %xmm14
	/* (2*s2 + 5*s3 - s4)/6 */
	vaddsd	%xmm2, %xmm2, %xmm5
	vmovsd	.LC_five(%rip), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vsubsd	%xmm4, %xmm5, %xmm5
	vmulsd	%xmm12, %xmm5, %xmm5
	vdivsd	.LC_six(%rip), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm14, %xmm14		/* r */

	/* ---------------- left-biased value ---------------- */
	vmulsd	.LC_p3(%rip), %xmm7, %xmm10
	vmulsd	.LC_p6(%rip), %xmm8, %xmm11
	vmulsd	.LC_p1(%rip), %xmm9, %xmm12
	vaddsd	%xmm11, %xmm10, %xmm13
	vaddsd	%xmm12, %xmm13, %xmm13
	vdivsd	%xmm13, %xmm10, %xmm10
	vdivsd	%xmm13, %xmm11, %xmm11
	vdivsd	%xmm13, %xmm12, %xmm12
	/* (-s0 + 5*s1 + 2*s2)/6 */
	vmovsd	.LC_five(%rip), %xmm6
	vmulsd	%xmm1, %xmm6, %xmm6
	vsubsd	%xmm0, %xmm6, %xmm5
	vaddsd	%xmm2, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm10, %xmm5, %xmm5
	vdivsd	.LC_six(%rip), %xmm5, %xmm15
	/* (2*s1 + 5*s2 - s3)/6 */
	vaddsd	%xmm1, %xmm1, %xmm5
	vmovsd	.LC_five(%rip), %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vsubsd	%xmm3, %xmm5, %xmm5
	vmulsd	%xmm11, %xmm5, %xmm5
	vdivsd	.LC_six(%rip), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm15, %xmm15
	/* (11*s2 - 7*s3 + 2*s4)/6 */
	vmovsd	.LC_eleven(%rip), %xmm6
	vmulsd	%xmm2, %xmm6, %xmm5
	vmovsd	.LC_seven(%rip), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm4, %xmm4, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm12, %xmm5, %xmm5
	vdivsd	.LC_six(%rip), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm15, %xmm15		/* l */

	/* ---------------- flattening blend ---------------- */
	vmovsd	oFLAT(%rsp), %xmm6
	vmovsd	.LC_one(%rip), %xmm5
	vsubsd	%xmm6, %xmm5, %xmm5		/* 1 - flat */
	vmulsd	%xmm5, %xmm2, %xmm13		/* (1-flat)*s2 */
	vmulsd	%xmm6, %xmm14, %xmm14
	vaddsd	%xmm13, %xmm14, %xmm14
	vmulsd	%xmm6, %xmm15, %xmm15
	vaddsd	%xmm13, %xmm15, %xmm15

	/* ---------------- monotonicity check ---------------- */
	vsubsd	%xmm2, %xmm14, %xmm5		/* r - s2 */
	vsubsd	%xmm15, %xmm2, %xmm6		/* s2 - l */
	vmulsd	%xmm6, %xmm5, %xmm5
	vxorpd	%xmm6, %xmm6, %xmm6
	vucomisd %xmm6, %xmm5
	ja	.Lkeep
	vmovapd	%xmm2, %xmm14
	vmovapd	%xmm2, %xmm15
.Lkeep:
	vmovsd	%xmm14, oRIGHT(%rsp,%r9,1)
	vmovsd	%xmm15, oLEFT(%rsp,%r9,1)
	addq	$8, %r9
	cmpq	$56, %r9
	jne	.Lweno

	/* clamp rho and p */
	vmovsd	oSMDN(%rsp), %xmm0
	vmovsd	oSMPR(%rsp), %xmm1
	vmaxsd	oLEFT+0(%rsp), %xmm0, %xmm2
	vmovsd	%xmm2, oLEFT+0(%rsp)
	vmaxsd	oRIGHT+0(%rsp), %xmm0, %xmm2
	vmovsd	%xmm2, oRIGHT+0(%rsp)
	vmaxsd	oLEFT+32(%rsp), %xmm1, %xmm2
	vmovsd	%xmm2, oLEFT+32(%rsp)
	vmaxsd	oRIGHT+32(%rsp), %xmm1, %xmm2
	vmovsd	%xmm2, oRIGHT+32(%rsp)

	testq	%rbx, %rbx
	js	.Lnoface			/* c = -1: no face yet */

/* ------------------- step 3: Riemann flux for face f = c ------------------- */
	vmovsd	oTINY(%rsp), %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	TINYCHK	oPREV+0
	TINYCHK	oLEFT+0
	TINYCHK	oPREV+32
	TINYCHK	oLEFT+32

	CALCSIDE oPREV, oUL, oFL, oEL, oCL
	CALCSIDE oLEFT, oUR, oFR, oER, oCR

	vmovsd	oPREV+8(%rsp), %xmm0		/* uL */
	vmovsd	oLEFT+8(%rsp), %xmm1		/* uR */
	vmovsd	oCL(%rsp), %xmm2
	vmovsd	oCR(%rsp), %xmm3
	vsubsd	%xmm2, %xmm0, %xmm4
	vsubsd	%xmm3, %xmm1, %xmm5
	vminsd	%xmm5, %xmm4, %xmm4		/* SL */
	vmovsd	%xmm4, oSL(%rsp)
	vaddsd	%xmm2, %xmm0, %xmm6
	vaddsd	%xmm3, %xmm1, %xmm7
	vmaxsd	%xmm7, %xmm6, %xmm6		/* SR */
	vmovsd	%xmm6, oSR(%rsp)

	cmpq	$0, oHYB(%rsp)
	je	.Lhllc
	cmpq	$0, (%r13,%rbx,8)		/* shock of cell f-1 */
	jne	.Lhll
	cmpq	$0, 8(%r13,%rbx,8)		/* shock of cell f   */
	jne	.Lhll

/* ---------------- HLLC path ---------------- */
.Lhllc:
	vmovsd	oSL(%rsp), %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vucomisd %xmm1, %xmm0
	jae	.LcopyFL			/* SL >= 0 */

	vmovsd	oSR(%rsp), %xmm1		/* SR */
	vmovsd	oPREV+0(%rsp), %xmm2		/* rhoL */
	vmovsd	oPREV+8(%rsp), %xmm3		/* uL */
	vmovsd	oLEFT+0(%rsp), %xmm4		/* rhoR */
	vmovsd	oLEFT+8(%rsp), %xmm5		/* uR */
	vsubsd	%xmm5, %xmm1, %xmm6		/* SR - uR */
	vsubsd	%xmm3, %xmm0, %xmm7		/* SL - uL */
	vmulsd	%xmm4, %xmm6, %xmm8		/* rhoR*(SR-uR) */
	vmulsd	%xmm2, %xmm7, %xmm9		/* rhoL*(SL-uL) */
	vmulsd	%xmm5, %xmm8, %xmm10
	vmulsd	%xmm3, %xmm9, %xmm11
	vsubsd	%xmm11, %xmm10, %xmm10
	vaddsd	oPREV+32(%rsp), %xmm10, %xmm10	/* + pL */
	vsubsd	oLEFT+32(%rsp), %xmm10, %xmm10	/* - pR */
	vsubsd	%xmm9, %xmm8, %xmm11
	vdivsd	%xmm11, %xmm10, %xmm10		/* qs */
	vmovsd	%xmm10, oQS(%rsp)
	vsubsd	%xmm3, %xmm10, %xmm12		/* qs - uL */
	vmulsd	%xmm9, %xmm12, %xmm12
	vaddsd	oPREV+32(%rsp), %xmm12, %xmm12	/* ps */
	vmovsd	%xmm12, oPS(%rsp)

	vxorpd	%xmm13, %xmm13, %xmm13
	vucomisd %xmm13, %xmm10
	jae	.Lk_left			/* qs >= 0 -> K = L */
	vucomisd %xmm13, %xmm1
	jb	.LcopyFR			/* SR < 0 */
	leaq	oLEFT(%rsp), %rax		/* K = R */
	leaq	oUR(%rsp), %rcx
	leaq	oFR(%rsp), %rdx
	leaq	oER(%rsp), %rsi
	vmovsd	%xmm1, oS(%rsp)			/* S = SR */
	jmp	.Lstar
.Lk_left:
	leaq	oPREV(%rsp), %rax		/* K = L */
	leaq	oUL(%rsp), %rcx
	leaq	oFL(%rsp), %rdx
	leaq	oEL(%rsp), %rsi
	vmovsd	%xmm0, oS(%rsp)			/* S = SL */
.Lstar:
	vmovsd	oS(%rsp), %xmm0			/* S  */
	vmovsd	oQS(%rsp), %xmm1		/* qs */
	vsubsd	%xmm1, %xmm0, %xmm2		/* d = S - qs */
	vmovsd	0(%rax), %xmm3			/* rhoK */
	vmovsd	8(%rax), %xmm4			/* uK   */
	vsubsd	%xmm4, %xmm0, %xmm5		/* S - uK */
	vmulsd	%xmm3, %xmm5, %xmm6
	vdivsd	%xmm2, %xmm6, %xmm6		/* Us0 */
	vmulsd	%xmm1, %xmm6, %xmm7		/* Us1 */
	vmovsd	16(%rax), %xmm8
	vmulsd	%xmm3, %xmm8, %xmm8
	vmulsd	%xmm5, %xmm8, %xmm8
	vdivsd	%xmm2, %xmm8, %xmm8		/* Us2 */
	vmovsd	24(%rax), %xmm9
	vmulsd	%xmm3, %xmm9, %xmm9
	vmulsd	%xmm5, %xmm9, %xmm9
	vdivsd	%xmm2, %xmm9, %xmm9		/* Us3 */
	vmovsd	(%rsi), %xmm10			/* EK */
	vmulsd	%xmm5, %xmm10, %xmm10
	vdivsd	%xmm2, %xmm10, %xmm10
	vmovsd	oPS(%rsp), %xmm11
	vmulsd	%xmm1, %xmm11, %xmm11		/* ps*qs */
	vmovsd	32(%rax), %xmm12		/* pK */
	vmulsd	%xmm4, %xmm12, %xmm12		/* pK*uK */
	vsubsd	%xmm12, %xmm11, %xmm11
	vdivsd	%xmm2, %xmm11, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10		/* Us4 */

	vsubsd	0(%rcx), %xmm6, %xmm6
	vmulsd	%xmm0, %xmm6, %xmm6
	vaddsd	0(%rdx), %xmm6, %xmm6
	vmovsd	%xmm6, oFO+0(%rsp)
	vsubsd	8(%rcx), %xmm7, %xmm7
	vmulsd	%xmm0, %xmm7, %xmm7
	vaddsd	8(%rdx), %xmm7, %xmm7
	vmovsd	%xmm7, oFO+8(%rsp)
	vsubsd	16(%rcx), %xmm8, %xmm8
	vmulsd	%xmm0, %xmm8, %xmm8
	vaddsd	16(%rdx), %xmm8, %xmm8
	vmovsd	%xmm8, oFO+16(%rsp)
	vsubsd	24(%rcx), %xmm9, %xmm9
	vmulsd	%xmm0, %xmm9, %xmm9
	vaddsd	24(%rdx), %xmm9, %xmm9
	vmovsd	%xmm9, oFO+24(%rsp)
	vsubsd	32(%rcx), %xmm10, %xmm10
	vmulsd	%xmm0, %xmm10, %xmm10
	vaddsd	32(%rdx), %xmm10, %xmm10
	vmovsd	%xmm10, oFO+32(%rsp)
	jmp	.Lvisc

/* ---------------- HLL path ---------------- */
.Lhll:
	vmovsd	oSL(%rsp), %xmm0		/* SL */
	vxorpd	%xmm1, %xmm1, %xmm1
	vucomisd %xmm1, %xmm0
	ja	.LcopyFL			/* SL > 0 */
	vmovsd	oSR(%rsp), %xmm2		/* SR */
	vucomisd %xmm1, %xmm2
	jb	.LcopyFR			/* SR < 0 */
	vmulsd	%xmm0, %xmm2, %xmm3		/* SR*SL */
	vsubsd	%xmm0, %xmm2, %xmm4		/* SR-SL */
	xorl	%eax, %eax
1:
	vmovsd	oFL(%rsp,%rax,1), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	oFR(%rsp,%rax,1), %xmm6
	vmulsd	%xmm0, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	oUR(%rsp,%rax,1), %xmm6
	vsubsd	oUL(%rsp,%rax,1), %xmm6, %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vdivsd	%xmm4, %xmm5, %xmm5
	vmovsd	%xmm5, oFO(%rsp,%rax,1)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	1b
	jmp	.Lvisc

.LcopyFL:
	vmovupd	oFL+0(%rsp), %xmm0
	vmovupd	oFL+16(%rsp), %xmm1
	vmovsd	oFL+32(%rsp), %xmm2
	vmovupd	%xmm0, oFO+0(%rsp)
	vmovupd	%xmm1, oFO+16(%rsp)
	vmovsd	%xmm2, oFO+32(%rsp)
	jmp	.Lvisc
.LcopyFR:
	vmovupd	oFR+0(%rsp), %xmm0
	vmovupd	oFR+16(%rsp), %xmm1
	vmovsd	oFR+32(%rsp), %xmm2
	vmovupd	%xmm0, oFO+0(%rsp)
	vmovupd	%xmm1, oFO+16(%rsp)
	vmovsd	%xmm2, oFO+32(%rsp)
	jmp	.Lvisc
.Lzeroflux:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovupd	%xmm0, oFO+0(%rsp)
	vmovupd	%xmm0, oFO+16(%rsp)
	vmovsd	%xmm0, oFO+32(%rsp)

/* ------------------- step 4: artificial viscosity ------------------- */
.Lvisc:
	leaq	-1(%rbx), %rax
	imulq	$56, %rax, %rax
	addq	%r12, %rax			/* &cell f-1 (A) */
	vmovsd	oCVIS(%rsp), %xmm15
	vmovsd	8(%rax), %xmm0			/* uA */
	vmovsd	64(%rax), %xmm1			/* uB */
	vsubsd	%xmm1, %xmm0, %xmm2		/* -(uB-uA) */
	vxorpd	%xmm3, %xmm3, %xmm3
	vmaxsd	%xmm3, %xmm2, %xmm2
	vmulsd	%xmm2, %xmm15, %xmm15		/* nu */

	CVEC	%rax, oUL			/* C_A */
	addq	$56, %rax
	CVEC	%rax, oUR			/* C_B */

	leaq	(%rbx,%rbx,4), %rcx		/* 5*f */
	leaq	(%r14,%rcx,8), %rcx		/* &flux[5*f] */
	xorl	%edx, %edx
1:
	vmovsd	oUL(%rsp,%rdx,1), %xmm0
	vsubsd	oUR(%rsp,%rdx,1), %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0
	vaddsd	oFO(%rsp,%rdx,1), %xmm0, %xmm0
	vmovsd	%xmm0, (%rcx,%rdx,1)
	addq	$8, %rdx
	cmpq	$40, %rdx
	jne	1b

/* ------------------- advance ------------------- */
.Lnoface:
	vmovupd	oRIGHT+0(%rsp), %xmm0
	vmovupd	oRIGHT+16(%rsp), %xmm1
	vmovupd	oRIGHT+32(%rsp), %xmm2
	vmovsd	oRIGHT+48(%rsp), %xmm3
	vmovupd	%xmm0, oPREV+0(%rsp)
	vmovupd	%xmm1, oPREV+16(%rsp)
	vmovupd	%xmm2, oPREV+32(%rsp)
	vmovsd	%xmm3, oPREV+48(%rsp)

	incq	%rbx
	cmpq	%r15, %rbx
	jle	.Lcell

	addq	$504, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux

/* ============================ constants ============================ */
	.section .rodata
	.align 16
.LC_abs:	.quad 0x7fffffffffffffff
		.quad 0x7fffffffffffffff
	.align 8
.LC_zero:	.double 0.0
.LC_one:	.double 1.0
.LC_half:	.double 0.5
.LC_quarter:	.double 0.25
.LC_three:	.double 3.0
.LC_four:	.double 4.0
.LC_five:	.double 5.0
.LC_six:	.double 6.0
.LC_seven:	.double 7.0
.LC_eleven:	.double 11.0
.LC_12:		.double 12.0
.LC_13:		.double 13.0
.LC_075:	.double 0.75
.LC_085:	.double 0.85
.LC_p1:		.double 0.1
.LC_p3:		.double 0.3
.LC_p6:		.double 0.6
.LC_e99:	.double 1e-99
.LC_e36:	.double 1e-36
	.section .note.GNU-stack,"",@progbits
