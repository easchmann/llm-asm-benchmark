/* ni_faceflux : WENO-Z reconstruction + HLL / HLLC Riemann flux
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 * x86-64 System V, GNU as, AT&T syntax, SSE2/AVX (no FMA, no AVX-512)
 */

	.set	PR,    0		/* right[c-1]  (L state), 7 doubles */
	.set	CLs,   64		/* left[c]     (R state)            */
	.set	CRs,   128		/* right[c]                         */
	.set	ULs,   192		/* U_L[5] / also C_A for viscosity  */
	.set	URs,   240		/* U_R[5] / also C_B for viscosity  */
	.set	FLs,   288		/* F_L[5]                           */
	.set	FRs,   336		/* F_R[5]                           */
	.set	Fs,    384		/* F[5]                             */
	.set	TINYs, 432
	.set	SDs,   440
	.set	SPs,   448
	.set	CVs,   456
	.set	HYBs,  464
	.set	FLATs, 472
	.set	SLs,   480
	.set	SRs,   488
	.set	QSs,   496
	.set	PSs,   504
	.set	FRAME, 536

/* ---- build conserved vector U and physical flux F of a face state ------ */
.macro	MKSTATE S, U, FF
	vmovsd	\S+0(%rsp), %xmm0		/* rho */
	vmovsd	\S+8(%rsp), %xmm1		/* u   */
	vmovsd	\S+16(%rsp), %xmm2		/* v   */
	vmovsd	\S+24(%rsp), %xmm3		/* w   */
	vmovsd	\S+32(%rsp), %xmm4		/* p   */
	vmovsd	\S+48(%rsp), %xmm5		/* re  */
	vmovsd	%xmm0, \U+0(%rsp)
	vmulsd	%xmm1, %xmm0, %xmm6		/* rho*u */
	vmovsd	%xmm6, \U+8(%rsp)
	vmulsd	%xmm2, %xmm0, %xmm7		/* rho*v */
	vmovsd	%xmm7, \U+16(%rsp)
	vmulsd	%xmm3, %xmm0, %xmm8		/* rho*w */
	vmovsd	%xmm8, \U+24(%rsp)
	vmulsd	%xmm1, %xmm1, %xmm9
	vmulsd	%xmm2, %xmm2, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vmulsd	%xmm3, %xmm3, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9		/* u^2+v^2+w^2 */
	vmulsd	.LChalf(%rip), %xmm0, %xmm10
	vmulsd	%xmm9, %xmm10, %xmm9
	vaddsd	%xmm5, %xmm9, %xmm9		/* E */
	vmovsd	%xmm9, \U+32(%rsp)
	vmovsd	%xmm6, \FF+0(%rsp)
	vmulsd	%xmm1, %xmm6, %xmm10
	vaddsd	%xmm4, %xmm10, %xmm10
	vmovsd	%xmm10, \FF+8(%rsp)
	vmulsd	%xmm1, %xmm7, %xmm10
	vmovsd	%xmm10, \FF+16(%rsp)
	vmulsd	%xmm1, %xmm8, %xmm10
	vmovsd	%xmm10, \FF+24(%rsp)
	vaddsd	%xmm4, %xmm9, %xmm10
	vmulsd	%xmm1, %xmm10, %xmm10
	vmovsd	%xmm10, \FF+32(%rsp)
.endm

/* ---- conserved vector of a raw cell of q at \D(%r11) ------------------- */
.macro	CONS D, DEST
	vmovsd	\D+0(%r11), %xmm4		/* rho */
	vmovsd	\D+8(%r11), %xmm5		/* u   */
	vmovsd	\D+16(%r11), %xmm6		/* v   */
	vmovsd	\D+24(%r11), %xmm7		/* w   */
	vmovsd	%xmm4, \DEST+0(%rsp)
	vmulsd	%xmm5, %xmm4, %xmm8
	vmovsd	%xmm8, \DEST+8(%rsp)
	vmulsd	%xmm6, %xmm4, %xmm8
	vmovsd	%xmm8, \DEST+16(%rsp)
	vmulsd	%xmm7, %xmm4, %xmm8
	vmovsd	%xmm8, \DEST+24(%rsp)
	vmulsd	%xmm5, %xmm5, %xmm9
	vmulsd	%xmm6, %xmm6, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vmulsd	%xmm7, %xmm7, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vmulsd	.LChalf(%rip), %xmm4, %xmm10
	vmulsd	%xmm9, %xmm10, %xmm9
	vaddsd	\D+48(%r11), %xmm9, %xmm9
	vmovsd	%xmm9, \DEST+32(%rsp)
.endm

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	.cfi_startproc
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$FRAME, %rsp

	movq	%rdi, %r15			/* n      */
	movq	%rsi, %r12			/* q      */
	movq	%rdx, %r14			/* shock  */
	movq	%rcx, HYBs(%rsp)		/* hybrid */
	movq	%r8,  %r13			/* flux   */
	vmovsd	%xmm0, TINYs(%rsp)
	vmovsd	%xmm1, SDs(%rsp)
	vmovsd	%xmm2, SPs(%rsp)
	vmovsd	%xmm3, CVs(%rsp)

	movq	$-1, %rbx			/* c = -1 */

/* ======================================================================== */
.Lcell:
	leaq	3(%rbx), %rax
	imulq	$56, %rax, %rax
	leaq	(%r12,%rax), %r11		/* &q[7*(c+3)] */

/* ---------------- 1. flattening coefficient ----------------------------- */
	vmovsd	88(%r11), %xmm0			/* p[c+1] */
	vsubsd	-24(%r11), %xmm0, %xmm0		/* - p[c-1] */
	vandpd	.LCabs(%rip), %xmm0, %xmm0	/* d1 */
	vmovsd	144(%r11), %xmm1		/* p[c+2] */
	vsubsd	-80(%r11), %xmm1, %xmm1		/* - p[c-2] */
	vandpd	.LCabs(%rip), %xmm1, %xmm1	/* d2 */
	vmaxsd	.LCtiny99(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* b */
	vmovsd	40(%r11), %xmm3			/* gamma[c] */
	vmulsd	32(%r11), %xmm3, %xmm3		/* gamma*p */
	vdivsd	%xmm3, %xmm0, %xmm3		/* z */
	vmovsd	.LC085(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vdivsd	.LC010(%rip), %xmm4, %xmm4
	vminsd	.LCone(%rip), %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4		/* a */
	vmovsd	.LCone(%rip), %xmm6		/* g = 1 */
	vmovsd	64(%r11), %xmm7			/* u[c+1] */
	vcomisd	8(%r11), %xmm7			/* u[c+1] : u[c] */
	jae	.Lnoflat
	vmovsd	.LC075(%rip), %xmm6
	vsubsd	%xmm3, %xmm6, %xmm6
	vdivsd	.LC050(%rip), %xmm6, %xmm6
	vminsd	.LCone(%rip), %xmm6, %xmm6
	vmaxsd	%xmm4, %xmm6, %xmm6
.Lnoflat:
	vminsd	.LCone(%rip), %xmm6, %xmm6
	vmovsd	%xmm6, FLATs(%rsp)

/* ---------------- 2. WENO-Z face states, k = 0 .. 6 --------------------- */
	xorl	%r10d, %r10d
.Lweno:
	vmovsd	-112(%r11,%r10,1), %xmm0	/* s0 */
	vmovsd	-56(%r11,%r10,1), %xmm1		/* s1 */
	vmovsd	(%r11,%r10,1), %xmm2		/* s2 */
	vmovsd	56(%r11,%r10,1), %xmm3		/* s3 */
	vmovsd	112(%r11,%r10,1), %xmm4		/* s4 */

	/* b1 -> xmm5 */
	vaddsd	%xmm1, %xmm1, %xmm6
	vsubsd	%xmm6, %xmm0, %xmm5
	vaddsd	%xmm2, %xmm5, %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.LC1312(%rip), %xmm5, %xmm5
	vmulsd	.LC4(%rip), %xmm1, %xmm6
	vsubsd	%xmm6, %xmm0, %xmm6
	vmulsd	.LC3(%rip), %xmm2, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LCqtr(%rip), %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5

	/* b2 -> xmm6 */
	vaddsd	%xmm2, %xmm2, %xmm7
	vsubsd	%xmm7, %xmm1, %xmm6
	vaddsd	%xmm3, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LC1312(%rip), %xmm6, %xmm6
	vsubsd	%xmm3, %xmm1, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	.LCqtr(%rip), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6

	/* b3 -> xmm7 */
	vaddsd	%xmm3, %xmm3, %xmm8
	vsubsd	%xmm8, %xmm2, %xmm7
	vaddsd	%xmm4, %xmm7, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	.LC1312(%rip), %xmm7, %xmm7
	vmulsd	.LC3(%rip), %xmm2, %xmm8
	vmulsd	.LC4(%rip), %xmm3, %xmm9
	vsubsd	%xmm9, %xmm8, %xmm8
	vaddsd	%xmm4, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.LCqtr(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7

	/* tau -> xmm8 */
	vsubsd	%xmm7, %xmm5, %xmm8
	vandpd	.LCabs(%rip), %xmm8, %xmm8

	/* c1,c2,c3 -> xmm5,xmm6,xmm7 */
	vaddsd	.LCeps(%rip), %xmm5, %xmm5
	vdivsd	%xmm5, %xmm8, %xmm5
	vaddsd	.LCone(%rip), %xmm5, %xmm5
	vaddsd	.LCeps(%rip), %xmm6, %xmm6
	vdivsd	%xmm6, %xmm8, %xmm6
	vaddsd	.LCone(%rip), %xmm6, %xmm6
	vaddsd	.LCeps(%rip), %xmm7, %xmm7
	vdivsd	%xmm7, %xmm8, %xmm7
	vaddsd	.LCone(%rip), %xmm7, %xmm7

	/* ------ right value -> xmm15 ------ */
	vmulsd	.LC01(%rip), %xmm5, %xmm9
	vmulsd	.LC06(%rip), %xmm6, %xmm10
	vmulsd	.LC03(%rip), %xmm7, %xmm11
	vaddsd	%xmm10, %xmm9, %xmm12
	vaddsd	%xmm11, %xmm12, %xmm12
	vdivsd	%xmm12, %xmm9, %xmm9
	vdivsd	%xmm12, %xmm10, %xmm10
	vdivsd	%xmm12, %xmm11, %xmm11
	/* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
	vmulsd	.LC2(%rip), %xmm0, %xmm13
	vmulsd	.LC7(%rip), %xmm1, %xmm14
	vsubsd	%xmm14, %xmm13, %xmm13
	vmulsd	.LC11(%rip), %xmm2, %xmm14
	vaddsd	%xmm14, %xmm13, %xmm13
	vdivsd	.LC6(%rip), %xmm13, %xmm13
	vmulsd	%xmm9, %xmm13, %xmm15
	/* R2 = (-s1 + 5*s2 + 2*s3)/6 */
	vmulsd	.LC5(%rip), %xmm2, %xmm13
	vsubsd	%xmm1, %xmm13, %xmm13
	vmulsd	.LC2(%rip), %xmm3, %xmm14
	vaddsd	%xmm14, %xmm13, %xmm13
	vdivsd	.LC6(%rip), %xmm13, %xmm13
	vmulsd	%xmm10, %xmm13, %xmm13
	vaddsd	%xmm13, %xmm15, %xmm15
	/* R3 = (2*s2 + 5*s3 - s4)/6 */
	vmulsd	.LC2(%rip), %xmm2, %xmm13
	vmulsd	.LC5(%rip), %xmm3, %xmm14
	vaddsd	%xmm14, %xmm13, %xmm13
	vsubsd	%xmm4, %xmm13, %xmm13
	vdivsd	.LC6(%rip), %xmm13, %xmm13
	vmulsd	%xmm11, %xmm13, %xmm13
	vaddsd	%xmm13, %xmm15, %xmm15

	/* ------ left value -> xmm8 ------ */
	vmulsd	.LC03(%rip), %xmm5, %xmm9
	vmulsd	.LC06(%rip), %xmm6, %xmm10
	vmulsd	.LC01(%rip), %xmm7, %xmm11
	vaddsd	%xmm10, %xmm9, %xmm12
	vaddsd	%xmm11, %xmm12, %xmm12
	vdivsd	%xmm12, %xmm9, %xmm9
	vdivsd	%xmm12, %xmm10, %xmm10
	vdivsd	%xmm12, %xmm11, %xmm11
	/* L1 = (-s0 + 5*s1 + 2*s2)/6 */
	vmulsd	.LC5(%rip), %xmm1, %xmm13
	vsubsd	%xmm0, %xmm13, %xmm13
	vmulsd	.LC2(%rip), %xmm2, %xmm14
	vaddsd	%xmm14, %xmm13, %xmm13
	vdivsd	.LC6(%rip), %xmm13, %xmm13
	vmulsd	%xmm9, %xmm13, %xmm8
	/* L2 = (2*s1 + 5*s2 - s3)/6 */
	vmulsd	.LC2(%rip), %xmm1, %xmm13
	vmulsd	.LC5(%rip), %xmm2, %xmm14
	vaddsd	%xmm14, %xmm13, %xmm13
	vsubsd	%xmm3, %xmm13, %xmm13
	vdivsd	.LC6(%rip), %xmm13, %xmm13
	vmulsd	%xmm10, %xmm13, %xmm13
	vaddsd	%xmm13, %xmm8, %xmm8
	/* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
	vmulsd	.LC11(%rip), %xmm2, %xmm13
	vmulsd	.LC7(%rip), %xmm3, %xmm14
	vsubsd	%xmm14, %xmm13, %xmm13
	vmulsd	.LC2(%rip), %xmm4, %xmm14
	vaddsd	%xmm14, %xmm13, %xmm13
	vdivsd	.LC6(%rip), %xmm13, %xmm13
	vmulsd	%xmm11, %xmm13, %xmm13
	vaddsd	%xmm13, %xmm8, %xmm8

	/* ------ flattening blend ------ */
	vmovsd	FLATs(%rsp), %xmm9
	vmovsd	.LCone(%rip), %xmm10
	vsubsd	%xmm9, %xmm10, %xmm10		/* 1-flat */
	vmulsd	%xmm10, %xmm2, %xmm11		/* (1-flat)*s2 */
	vmulsd	%xmm9, %xmm8, %xmm8
	vaddsd	%xmm11, %xmm8, %xmm8		/* l */
	vmulsd	%xmm9, %xmm15, %xmm15
	vaddsd	%xmm11, %xmm15, %xmm15		/* r */

	/* ------ monotonicity check ------ */
	vsubsd	%xmm2, %xmm15, %xmm12		/* r - s2 */
	vsubsd	%xmm8, %xmm2, %xmm13		/* s2 - l */
	vmulsd	%xmm13, %xmm12, %xmm12
	vxorpd	%xmm14, %xmm14, %xmm14
	vcomisd	%xmm14, %xmm12
	ja	.Lkeep
	vmovapd	%xmm2, %xmm8
	vmovapd	%xmm2, %xmm15
.Lkeep:
	vmovsd	%xmm8, CLs(%rsp,%r10,1)
	vmovsd	%xmm15, CRs(%rsp,%r10,1)
	addq	$8, %r10
	cmpq	$56, %r10
	jne	.Lweno

	/* floors on rho and p */
	vmovsd	SDs(%rsp), %xmm0
	vmovsd	SPs(%rsp), %xmm1
	vmovsd	CLs+0(%rsp), %xmm2
	vmaxsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, CLs+0(%rsp)
	vmovsd	CLs+32(%rsp), %xmm2
	vmaxsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, CLs+32(%rsp)
	vmovsd	CRs+0(%rsp), %xmm2
	vmaxsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, CRs+0(%rsp)
	vmovsd	CRs+32(%rsp), %xmm2
	vmaxsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, CRs+32(%rsp)

	cmpq	$0, %rbx
	jl	.Lnext

/* ---------------- 3. Riemann flux for face f = c ------------------------ */
	vmovsd	PR+0(%rsp), %xmm0
	vminsd	CLs+0(%rsp), %xmm0, %xmm0
	vminsd	PR+32(%rsp), %xmm0, %xmm0
	vminsd	CLs+32(%rsp), %xmm0, %xmm0
	vcomisd	TINYs(%rsp), %xmm0
	jb	.Lzeroflux

	MKSTATE PR, ULs, FLs
	MKSTATE CLs, URs, FRs

	/* sound speeds and signal speeds */
	vmovsd	PR+40(%rsp), %xmm0
	vmulsd	PR+32(%rsp), %xmm0, %xmm0
	vdivsd	PR+0(%rsp), %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0		/* c_L */
	vmovsd	CLs+40(%rsp), %xmm1
	vmulsd	CLs+32(%rsp), %xmm1, %xmm1
	vdivsd	CLs+0(%rsp), %xmm1, %xmm1
	vsqrtsd	%xmm1, %xmm1, %xmm1		/* c_R */
	vmovsd	PR+8(%rsp), %xmm2		/* u_L */
	vmovsd	CLs+8(%rsp), %xmm3		/* u_R */
	vsubsd	%xmm0, %xmm2, %xmm4
	vsubsd	%xmm1, %xmm3, %xmm5
	vminsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, SLs(%rsp)		/* SL */
	vaddsd	%xmm0, %xmm2, %xmm4
	vaddsd	%xmm1, %xmm3, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, SRs(%rsp)		/* SR */

	/* hybrid + shock ? */
	cmpq	$0, HYBs(%rsp)
	je	.Lnohll
	movq	(%r14,%rbx,8), %rax		/* shock of cell f-1 */
	orq	8(%r14,%rbx,8), %rax		/* shock of cell f   */
	testq	%rax, %rax
	je	.Lnohll

	/* ---- HLL ---- */
	vxorpd	%xmm1, %xmm1, %xmm1
	vmovsd	SLs(%rsp), %xmm0
	vcomisd	%xmm1, %xmm0
	ja	.LcopyFL			/* SL > 0 */
	vmovsd	SRs(%rsp), %xmm0
	vcomisd	%xmm1, %xmm0
	jb	.LcopyFR			/* SR < 0 */
	vmovsd	SRs(%rsp), %xmm5
	vmovsd	SLs(%rsp), %xmm6
	vsubsd	%xmm6, %xmm5, %xmm7		/* SR - SL */
	vmulsd	%xmm6, %xmm5, %xmm8		/* SR*SL   */
	xorl	%r9d, %r9d
.Lhllloop:
	vmovsd	FLs(%rsp,%r9,1), %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vmovsd	FRs(%rsp,%r9,1), %xmm1
	vmulsd	%xmm6, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	URs(%rsp,%r9,1), %xmm2
	vsubsd	ULs(%rsp,%r9,1), %xmm2, %xmm2
	vmulsd	%xmm8, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, Fs(%rsp,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jne	.Lhllloop
	jmp	.Lvisc

	/* ---- HLLC ---- */
.Lnohll:
	vxorpd	%xmm1, %xmm1, %xmm1
	vmovsd	SLs(%rsp), %xmm0
	vcomisd	%xmm1, %xmm0
	jae	.LcopyFL			/* SL >= 0 */
	vmovsd	SRs(%rsp), %xmm0
	vcomisd	%xmm1, %xmm0
	jb	.LcopyFR			/* SR < 0 */

	vmovsd	SLs(%rsp), %xmm0
	vsubsd	PR+8(%rsp), %xmm0, %xmm0
	vmulsd	PR+0(%rsp), %xmm0, %xmm0	/* lm */
	vmovsd	SRs(%rsp), %xmm1
	vsubsd	CLs+8(%rsp), %xmm1, %xmm1
	vmulsd	CLs+0(%rsp), %xmm1, %xmm1	/* rm */
	vmovsd	CLs+8(%rsp), %xmm2
	vmulsd	%xmm1, %xmm2, %xmm2		/* rm*u_R */
	vmovsd	PR+8(%rsp), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3		/* lm*u_L */
	vsubsd	%xmm3, %xmm2, %xmm2
	vaddsd	PR+32(%rsp), %xmm2, %xmm2
	vsubsd	CLs+32(%rsp), %xmm2, %xmm2
	vsubsd	%xmm0, %xmm1, %xmm4		/* rm - lm */
	vdivsd	%xmm4, %xmm2, %xmm2		/* qs */
	vsubsd	PR+8(%rsp), %xmm2, %xmm5
	vmulsd	%xmm0, %xmm5, %xmm5
	vaddsd	PR+32(%rsp), %xmm5, %xmm5	/* ps */
	vmovsd	%xmm2, QSs(%rsp)
	vmovsd	%xmm5, PSs(%rsp)

	vxorpd	%xmm6, %xmm6, %xmm6
	vcomisd	%xmm6, %xmm2
	jb	.LKR
	leaq	PR(%rsp), %rsi
	leaq	ULs(%rsp), %rdi
	leaq	FLs(%rsp), %rdx
	vmovsd	SLs(%rsp), %xmm7		/* S = SL */
	jmp	.LKdone
.LKR:
	leaq	CLs(%rsp), %rsi
	leaq	URs(%rsp), %rdi
	leaq	FRs(%rsp), %rdx
	vmovsd	SRs(%rsp), %xmm7		/* S = SR */
.LKdone:
	vmovsd	8(%rsi), %xmm8
	vsubsd	%xmm8, %xmm7, %xmm8		/* nk = S - u_K */
	vmovsd	QSs(%rsp), %xmm9		/* qs */
	vsubsd	%xmm9, %xmm7, %xmm10		/* dk = S - qs */

	/* component 0 */
	vmovsd	(%rsi), %xmm11
	vmulsd	%xmm8, %xmm11, %xmm11
	vdivsd	%xmm10, %xmm11, %xmm11		/* m = rho_K*nk/dk */
	vmovsd	(%rdi), %xmm12
	vsubsd	%xmm12, %xmm11, %xmm13
	vmulsd	%xmm7, %xmm13, %xmm13
	vaddsd	(%rdx), %xmm13, %xmm13
	vmovsd	%xmm13, Fs+0(%rsp)
	/* component 1 */
	vmulsd	%xmm9, %xmm11, %xmm14
	vsubsd	8(%rdi), %xmm14, %xmm13
	vmulsd	%xmm7, %xmm13, %xmm13
	vaddsd	8(%rdx), %xmm13, %xmm13
	vmovsd	%xmm13, Fs+8(%rsp)
	/* component 2 */
	vmovsd	16(%rdi), %xmm14
	vmulsd	%xmm8, %xmm14, %xmm15
	vdivsd	%xmm10, %xmm15, %xmm15
	vsubsd	%xmm14, %xmm15, %xmm13
	vmulsd	%xmm7, %xmm13, %xmm13
	vaddsd	16(%rdx), %xmm13, %xmm13
	vmovsd	%xmm13, Fs+16(%rsp)
	/* component 3 */
	vmovsd	24(%rdi), %xmm14
	vmulsd	%xmm8, %xmm14, %xmm15
	vdivsd	%xmm10, %xmm15, %xmm15
	vsubsd	%xmm14, %xmm15, %xmm13
	vmulsd	%xmm7, %xmm13, %xmm13
	vaddsd	24(%rdx), %xmm13, %xmm13
	vmovsd	%xmm13, Fs+24(%rsp)
	/* component 4 */
	vmovsd	32(%rdi), %xmm14
	vmulsd	%xmm8, %xmm14, %xmm15
	vmovsd	PSs(%rsp), %xmm0
	vmulsd	%xmm9, %xmm0, %xmm0		/* ps*qs */
	vaddsd	%xmm0, %xmm15, %xmm15
	vmovsd	32(%rsi), %xmm0			/* p_K */
	vmulsd	8(%rsi), %xmm0, %xmm0		/* p_K*u_K */
	vsubsd	%xmm0, %xmm15, %xmm15
	vdivsd	%xmm10, %xmm15, %xmm15
	vsubsd	%xmm14, %xmm15, %xmm13
	vmulsd	%xmm7, %xmm13, %xmm13
	vaddsd	32(%rdx), %xmm13, %xmm13
	vmovsd	%xmm13, Fs+32(%rsp)
	jmp	.Lvisc

.LcopyFL:
	vmovupd	FLs(%rsp), %ymm0
	vmovupd	%ymm0, Fs(%rsp)
	vmovsd	FLs+32(%rsp), %xmm1
	vmovsd	%xmm1, Fs+32(%rsp)
	jmp	.Lvisc

.LcopyFR:
	vmovupd	FRs(%rsp), %ymm0
	vmovupd	%ymm0, Fs(%rsp)
	vmovsd	FRs+32(%rsp), %xmm1
	vmovsd	%xmm1, Fs+32(%rsp)
	jmp	.Lvisc

.Lzeroflux:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, Fs+0(%rsp)
	vmovsd	%xmm0, Fs+8(%rsp)
	vmovsd	%xmm0, Fs+16(%rsp)
	vmovsd	%xmm0, Fs+24(%rsp)
	vmovsd	%xmm0, Fs+32(%rsp)

/* ---------------- 4. artificial viscosity ------------------------------- */
.Lvisc:
	vmovsd	CVs(%rsp), %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vucomisd %xmm1, %xmm0
	je	.Lstore

	vmovsd	-48(%r11), %xmm2		/* u of cell f-1 */
	vsubsd	8(%r11), %xmm2, %xmm2		/* - u of cell f */
	vmaxsd	%xmm1, %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2		/* nu */

	CONS -56, ULs				/* C_A */
	CONS 0, URs				/* C_B */

	xorl	%r9d, %r9d
.Lviscloop:
	vmovsd	ULs(%rsp,%r9,1), %xmm3
	vsubsd	URs(%rsp,%r9,1), %xmm3, %xmm3
	vmulsd	%xmm2, %xmm3, %xmm3
	vaddsd	Fs(%rsp,%r9,1), %xmm3, %xmm3
	vmovsd	%xmm3, Fs(%rsp,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jne	.Lviscloop

.Lstore:
	leaq	(%rbx,%rbx,4), %rax		/* 5*f */
	leaq	(%r13,%rax,8), %rax
	vmovupd	Fs(%rsp), %ymm0
	vmovupd	%ymm0, (%rax)
	vmovsd	Fs+32(%rsp), %xmm1
	vmovsd	%xmm1, 32(%rax)

/* ---------------- advance ---------------------------------------------- */
.Lnext:
	vmovupd	CRs(%rsp), %ymm0
	vmovupd	CRs+32(%rsp), %ymm1
	vmovupd	%ymm0, PR(%rsp)
	vmovupd	%ymm1, PR+32(%rsp)
	incq	%rbx
	cmpq	%r15, %rbx
	jle	.Lcell

	vzeroupper
	addq	$FRAME, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.cfi_endproc
	.size	ni_faceflux, .-ni_faceflux

/* ---------------- constants -------------------------------------------- */
	.section .rodata
	.align	16
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.LCone:		.double	1.0
.LChalf:	.double	0.5
.LCqtr:		.double	0.25
.LC2:		.double	2.0
.LC3:		.double	3.0
.LC4:		.double	4.0
.LC5:		.double	5.0
.LC6:		.double	6.0
.LC7:		.double	7.0
.LC11:		.double	11.0
.LC1312:	.quad	0x3ff1555555555555	/* 13.0/12.0 */
.LCeps:		.double	1e-36
.LCtiny99:	.double	1e-99
.LC085:		.double	0.85
.LC010:		.double	0.10
.LC075:		.double	0.75
.LC050:		.double	0.50
.LC01:		.double	0.1
.LC06:		.double	0.6
.LC03:		.double	0.3

	.section	.note.GNU-stack,"",@progbits
