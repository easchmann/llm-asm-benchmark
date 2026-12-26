/* spark_faceflux: WENO reconstruction + HLL/HLLC Riemann fluxes + artificial viscosity
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 *  rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
 *  xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 *
 * Register conventions inside this file (all code below belongs to one function,
 * internal helpers are reached with `call` to local labels):
 *
 *   rbx = &Q(0,0)  (= q + 7*4*8)      cell i field v  ->  56*i + 8*v
 *   r12 = flux,  r13 = shock,  r14 = n,  r15 = c (current cell)
 *
 * Stack frame (rbp relative; pushed regs occupy -8..-40):
 */
	.equ	oPREVP, -104		/* double prevp[7] */
	.equ	oQM,    -160		/* double qm[7]    */
	.equ	oQP,    -216		/* double qp[7]    */
	.equ	oUL,    -256		/* double UL[5]    */
	.equ	oUR,    -296		/* double UR[5]    */
	.equ	oFL,    -336		/* double FL[5]    */
	.equ	oFR,    -376		/* double FR[5]    */
	.equ	oUS,    -416		/* double US[5]    */
	.equ	oTINY,  -424
	.equ	oSDENS, -432
	.equ	oSPRES, -440
	.equ	oCVISC, -448
	.equ	oHYB,   -456

	.text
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
	subq	$480, %rsp

	movq	%rdi, %r14			/* n                */
	leaq	224(%rsi), %rbx			/* &Q(0,0)          */
	movq	%rdx, %r13			/* shock            */
	movq	%r8, %r12			/* flux             */
	movq	%rcx, oHYB(%rbp)
	movsd	%xmm0, oTINY(%rbp)
	movsd	%xmm1, oSDENS(%rbp)
	movsd	%xmm2, oSPRES(%rbp)
	movsd	%xmm3, oCVISC(%rbp)

	movq	$-1, %r15			/* c = -1           */

/* ------------------------------- main loop ------------------------------- */
.Lmain:
	movq	%r15, %rdi
	call	.Lflatten			/* xmm0 = f         */
	movq	%r15, %rdi
	call	.Lreconstruct			/* fills qm, qp     */

	testq	%r15, %r15
	js	.Lnoflux

	/* hll = hybrid && (shock[c] || shock[c+1]) */
	xorl	%ecx, %ecx
	cmpq	$0, oHYB(%rbp)
	je	.Lnohyb
	movq	(%r13,%r15,8), %rcx
	orq	8(%r13,%r15,8), %rcx
.Lnohyb:
	leaq	oPREVP(%rbp), %rdi
	leaq	oQM(%rbp), %rsi
	movq	%r15, %rax
	imulq	$40, %rax, %rax
	addq	%r12, %rax			/* F = flux + 5*c   */
	movsd	oTINY(%rbp), %xmm0
	call	.Lriemann

	/* ---- artificial viscosity ---- */
	movq	%r15, %rax
	imulq	$56, %rax, %rax
	leaq	(%rbx,%rax), %rsi		/* b = &Q(c,0)      */
	leaq	-56(%rsi), %rdi			/* a = &Q(c-1,0)    */
	movq	%r15, %rax
	imulq	$40, %rax, %rax
	addq	%r12, %rax			/* F                */

	movsd	8(%rdi), %xmm1			/* a[VELX]          */
	subsd	8(%rsi), %xmm1			/* d = -(b-a)       */
	xorpd	%xmm0, %xmm0
	maxsd	%xmm0, %xmm1			/* d>0 ? d : 0      */
	mulsd	oCVISC(%rbp), %xmm1		/* avisc            */

	/* ea */
	movsd	8(%rdi), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	16(%rdi), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(%rdi), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	(%rdi), %xmm4
	mulsd	.Lhalf(%rip), %xmm4
	mulsd	%xmm2, %xmm4
	addsd	48(%rdi), %xmm4			/* ea               */
	/* eb */
	movsd	8(%rsi), %xmm2
	mulsd	%xmm2, %xmm2
	movsd	16(%rsi), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	24(%rsi), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm2
	movsd	(%rsi), %xmm5
	mulsd	.Lhalf(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	48(%rsi), %xmm5			/* eb               */

	/* F[0] += avisc*(a0-b0) */
	movsd	(%rdi), %xmm6
	subsd	(%rsi), %xmm6
	mulsd	%xmm1, %xmm6
	addsd	(%rax), %xmm6
	movsd	%xmm6, (%rax)
	/* F[1] */
	movsd	(%rdi), %xmm6
	mulsd	8(%rdi), %xmm6
	movsd	(%rsi), %xmm7
	mulsd	8(%rsi), %xmm7
	subsd	%xmm7, %xmm6
	mulsd	%xmm1, %xmm6
	addsd	8(%rax), %xmm6
	movsd	%xmm6, 8(%rax)
	/* F[2] */
	movsd	(%rdi), %xmm6
	mulsd	16(%rdi), %xmm6
	movsd	(%rsi), %xmm7
	mulsd	16(%rsi), %xmm7
	subsd	%xmm7, %xmm6
	mulsd	%xmm1, %xmm6
	addsd	16(%rax), %xmm6
	movsd	%xmm6, 16(%rax)
	/* F[3] */
	movsd	(%rdi), %xmm6
	mulsd	24(%rdi), %xmm6
	movsd	(%rsi), %xmm7
	mulsd	24(%rsi), %xmm7
	subsd	%xmm7, %xmm6
	mulsd	%xmm1, %xmm6
	addsd	24(%rax), %xmm6
	movsd	%xmm6, 24(%rax)
	/* F[4] */
	subsd	%xmm5, %xmm4
	mulsd	%xmm1, %xmm4
	addsd	32(%rax), %xmm4
	movsd	%xmm4, 32(%rax)

.Lnoflux:
	/* prevp[] = qp[] */
	movupd	oQP(%rbp), %xmm0
	movupd	%xmm0, oPREVP(%rbp)
	movupd	oQP+16(%rbp), %xmm0
	movupd	%xmm0, oPREVP+16(%rbp)
	movupd	oQP+32(%rbp), %xmm0
	movupd	%xmm0, oPREVP+32(%rbp)
	movsd	oQP+48(%rbp), %xmm0
	movsd	%xmm0, oPREVP+48(%rbp)

	incq	%r15
	cmpq	%r14, %r15
	jle	.Lmain

	addq	$480, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

/* ============================== flattening ==============================
 * in : rdi = i     out: xmm0 = m
 * clobbers rax,r9,r10,r11, xmm0-xmm10
 */
.Lflatten:
	leaq	-1(%rdi), %rax			/* ii = i-1         */
	leaq	2(%rdi), %r9			/* bound            */
	movsd	.Lone(%rip), %xmm7		/* m = 1.0          */
.Lflat_loop:
	imulq	$56, %rax, %r10
	leaq	(%rbx,%r10), %r11		/* &Q(ii,0)         */

	movsd	88(%r11), %xmm0			/* Q(ii+1,PRES)     */
	subsd	-24(%r11), %xmm0		/* - Q(ii-1,PRES)   */
	andpd	.Labs(%rip), %xmm0		/* ad               */
	movsd	144(%r11), %xmm1		/* Q(ii+2,PRES)     */
	subsd	-80(%r11), %xmm1		/* - Q(ii-2,PRES)   */
	andpd	.Labs(%rip), %xmm1		/* ad2              */
	movsd	.Le99(%rip), %xmm2
	maxsd	%xmm2, %xmm1			/* ad2>1e-99?ad2:.. */
	movapd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3			/* beta             */
	movsd	40(%r11), %xmm4			/* GAMC             */
	mulsd	32(%r11), %xmm4			/* *PRES            */
	movapd	%xmm0, %xmm5
	divsd	%xmm4, %xmm5			/* z                */
	movsd	.Lp85(%rip), %xmm6
	subsd	%xmm3, %xmm6
	divsd	.Lden10(%rip), %xmm6		/* f                */
	minsd	.Lone(%rip), %xmm6
	xorpd	%xmm8, %xmm8
	maxsd	%xmm8, %xmm6

	movsd	64(%r11), %xmm9			/* Q(ii+1,VELX)     */
	ucomisd	-48(%r11), %xmm9		/* vs Q(ii-1,VELX)  */
	jnb	.Lflat_else
	movsd	.Lp75(%rip), %xmm10
	subsd	%xmm5, %xmm10
	mulsd	.Ltwo(%rip), %xmm10		/* /(0.75-0.25)     */
	minsd	.Lone(%rip), %xmm10
	maxsd	%xmm10, %xmm6
	jmp	.Lflat_have
.Lflat_else:
	movsd	.Lone(%rip), %xmm6
.Lflat_have:
	minsd	%xmm6, %xmm7			/* m = min(m,f)     */
	incq	%rax
	cmpq	%r9, %rax
	jl	.Lflat_loop
	movapd	%xmm7, %xmm0
	ret

/* ============================== reconstruct =============================
 * in : rdi = i, xmm0 = f   out: qm[], qp[] on frame
 * clobbers rax,r10,r11, xmm0-xmm15
 */
.Lreconstruct:
	imulq	$56, %rdi, %rax
	leaq	(%rbx,%rax), %r11		/* &Q(i,0)          */
	movapd	%xmm0, %xmm8			/* f                */
	movsd	.Lone(%rip), %xmm9
	subsd	%xmm8, %xmm9			/* 1-f              */
	xorl	%r10d, %r10d			/* 8*v              */
.Lrec_loop:
	movsd	-112(%r11,%r10), %xmm0		/* s0 */
	movsd	-56(%r11,%r10), %xmm1		/* s1 */
	movsd	(%r11,%r10), %xmm2		/* s2 */
	movsd	56(%r11,%r10), %xmm3		/* s3 */
	movsd	112(%r11,%r10), %xmm4		/* s4 */

	/* b1 */
	movapd	%xmm1, %xmm10
	mulsd	.Ltwo(%rip), %xmm10
	movapd	%xmm0, %xmm11
	subsd	%xmm10, %xmm11
	addsd	%xmm2, %xmm11			/* t */
	movapd	%xmm1, %xmm12
	mulsd	.Lfour(%rip), %xmm12
	movapd	%xmm0, %xmm13
	subsd	%xmm12, %xmm13
	movapd	%xmm2, %xmm12
	mulsd	.Lthree(%rip), %xmm12
	addsd	%xmm12, %xmm13			/* u */
	mulsd	%xmm11, %xmm11
	mulsd	.Lc1312(%rip), %xmm11
	mulsd	%xmm13, %xmm13
	mulsd	.Lquarter(%rip), %xmm13
	addsd	%xmm13, %xmm11
	movapd	%xmm11, %xmm5			/* b1 */

	/* b2 */
	movapd	%xmm2, %xmm10
	mulsd	.Ltwo(%rip), %xmm10
	movapd	%xmm1, %xmm11
	subsd	%xmm10, %xmm11
	addsd	%xmm3, %xmm11			/* t */
	movapd	%xmm1, %xmm13
	subsd	%xmm3, %xmm13			/* u */
	mulsd	%xmm11, %xmm11
	mulsd	.Lc1312(%rip), %xmm11
	mulsd	%xmm13, %xmm13
	mulsd	.Lquarter(%rip), %xmm13
	addsd	%xmm13, %xmm11
	movapd	%xmm11, %xmm6			/* b2 */

	/* b3 */
	movapd	%xmm3, %xmm10
	mulsd	.Ltwo(%rip), %xmm10
	movapd	%xmm2, %xmm11
	subsd	%xmm10, %xmm11
	addsd	%xmm4, %xmm11			/* t */
	movapd	%xmm2, %xmm13
	mulsd	.Lthree(%rip), %xmm13
	movapd	%xmm3, %xmm12
	mulsd	.Lfour(%rip), %xmm12
	subsd	%xmm12, %xmm13
	addsd	%xmm4, %xmm13			/* u */
	mulsd	%xmm11, %xmm11
	mulsd	.Lc1312(%rip), %xmm11
	mulsd	%xmm13, %xmm13
	mulsd	.Lquarter(%rip), %xmm13
	addsd	%xmm13, %xmm11
	movapd	%xmm11, %xmm7			/* b3 */

	/* tau and weights */
	movapd	%xmm5, %xmm10
	subsd	%xmm7, %xmm10
	andpd	.Labs(%rip), %xmm10		/* tau */
	addsd	.Lc1em36(%rip), %xmm5
	movapd	%xmm10, %xmm11
	divsd	%xmm5, %xmm11
	addsd	.Lone(%rip), %xmm11
	movapd	%xmm11, %xmm5
	addsd	.Lc1em36(%rip), %xmm6
	movapd	%xmm10, %xmm11
	divsd	%xmm6, %xmm11
	addsd	.Lone(%rip), %xmm11
	movapd	%xmm11, %xmm6
	addsd	.Lc1em36(%rip), %xmm7
	movapd	%xmm10, %xmm11
	divsd	%xmm7, %xmm11
	addsd	.Lone(%rip), %xmm11
	movapd	%xmm11, %xmm7

	/* ---- up ---- */
	movapd	%xmm5, %xmm10
	mulsd	.Lp1(%rip), %xmm10		/* a1 = 0.1*b1 */
	movapd	%xmm6, %xmm11
	mulsd	.Lp6(%rip), %xmm11		/* a2 = 0.6*b2 */
	movapd	%xmm7, %xmm12
	mulsd	.Lp3(%rip), %xmm12		/* a3 = 0.3*b3 */
	movapd	%xmm10, %xmm13
	addsd	%xmm11, %xmm13
	addsd	%xmm12, %xmm13
	movsd	.Lone(%rip), %xmm14
	divsd	%xmm13, %xmm14			/* inv */
	mulsd	%xmm14, %xmm10
	mulsd	%xmm14, %xmm11
	mulsd	%xmm14, %xmm12
	/* P1 */
	movapd	%xmm0, %xmm13
	mulsd	.Lc13(%rip), %xmm13
	movapd	%xmm1, %xmm15
	mulsd	.Lcm76(%rip), %xmm15
	addsd	%xmm15, %xmm13
	movapd	%xmm2, %xmm15
	mulsd	.Lc116(%rip), %xmm15
	addsd	%xmm15, %xmm13
	mulsd	%xmm13, %xmm10
	/* P2 */
	movapd	%xmm1, %xmm13
	mulsd	.Lcm16(%rip), %xmm13
	movapd	%xmm2, %xmm15
	mulsd	.Lc56(%rip), %xmm15
	addsd	%xmm15, %xmm13
	movapd	%xmm3, %xmm15
	mulsd	.Lc13(%rip), %xmm15
	addsd	%xmm15, %xmm13
	mulsd	%xmm13, %xmm11
	/* P3 */
	movapd	%xmm2, %xmm13
	mulsd	.Lc13(%rip), %xmm13
	movapd	%xmm3, %xmm15
	mulsd	.Lc56(%rip), %xmm15
	addsd	%xmm15, %xmm13
	movapd	%xmm4, %xmm15
	mulsd	.Lcm16(%rip), %xmm15
	addsd	%xmm15, %xmm13
	mulsd	%xmm13, %xmm12
	addsd	%xmm11, %xmm10
	addsd	%xmm12, %xmm10
	mulsd	%xmm8, %xmm10			/* f*up */
	movapd	%xmm9, %xmm13
	mulsd	%xmm2, %xmm13			/* (1-f)*s2 */
	addsd	%xmm13, %xmm10
	movapd	%xmm10, %xmm15			/* up */

	/* ---- um ---- */
	movapd	%xmm5, %xmm10
	mulsd	.Lp3(%rip), %xmm10		/* a1 = 0.3*b1 */
	movapd	%xmm6, %xmm11
	mulsd	.Lp6(%rip), %xmm11		/* a2 = 0.6*b2 */
	movapd	%xmm7, %xmm12
	mulsd	.Lp1(%rip), %xmm12		/* a3 = 0.1*b3 */
	movapd	%xmm10, %xmm13
	addsd	%xmm11, %xmm13
	addsd	%xmm12, %xmm13
	movsd	.Lone(%rip), %xmm14
	divsd	%xmm13, %xmm14			/* inv */
	mulsd	%xmm14, %xmm10
	mulsd	%xmm14, %xmm11
	mulsd	%xmm14, %xmm12
	/* Q1 */
	movapd	%xmm0, %xmm13
	mulsd	.Lcm16(%rip), %xmm13
	movapd	%xmm1, %xmm14
	mulsd	.Lc56(%rip), %xmm14
	addsd	%xmm14, %xmm13
	movapd	%xmm2, %xmm14
	mulsd	.Lc13(%rip), %xmm14
	addsd	%xmm14, %xmm13
	mulsd	%xmm13, %xmm10
	/* Q2 */
	movapd	%xmm1, %xmm13
	mulsd	.Lc13(%rip), %xmm13
	movapd	%xmm2, %xmm14
	mulsd	.Lc56(%rip), %xmm14
	addsd	%xmm14, %xmm13
	movapd	%xmm3, %xmm14
	mulsd	.Lcm16(%rip), %xmm14
	addsd	%xmm14, %xmm13
	mulsd	%xmm13, %xmm11
	/* Q3 */
	movapd	%xmm2, %xmm13
	mulsd	.Lc116(%rip), %xmm13
	movapd	%xmm3, %xmm14
	mulsd	.Lcm76(%rip), %xmm14
	addsd	%xmm14, %xmm13
	movapd	%xmm4, %xmm14
	mulsd	.Lc13(%rip), %xmm14
	addsd	%xmm14, %xmm13
	mulsd	%xmm13, %xmm12
	addsd	%xmm11, %xmm10
	addsd	%xmm12, %xmm10
	mulsd	%xmm8, %xmm10			/* f*um */
	movapd	%xmm9, %xmm13
	mulsd	%xmm2, %xmm13
	addsd	%xmm13, %xmm10
	movapd	%xmm10, %xmm14			/* um */

	/* monotonicity check */
	movapd	%xmm15, %xmm10
	subsd	%xmm2, %xmm10			/* up - s2 */
	movapd	%xmm2, %xmm11
	subsd	%xmm14, %xmm11			/* s2 - um */
	mulsd	%xmm11, %xmm10
	xorpd	%xmm11, %xmm11
	ucomisd	%xmm10, %xmm11			/* 0 vs prod */
	jb	.Lrec_noclamp
	movapd	%xmm2, %xmm15
	movapd	%xmm2, %xmm14
.Lrec_noclamp:
	movsd	%xmm15, oQP(%rbp,%r10)
	movsd	%xmm14, oQM(%rbp,%r10)
	addq	$8, %r10
	cmpq	$56, %r10
	jne	.Lrec_loop

	/* floors */
	movsd	oSDENS(%rbp), %xmm0
	movsd	oQP(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, oQP(%rbp)
	movsd	oQM(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, oQM(%rbp)
	movsd	oSPRES(%rbp), %xmm0
	movsd	oQP+32(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, oQP+32(%rbp)
	movsd	oQM+32(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, oQM+32(%rbp)
	ret

/* ================================ riemann ===============================
 * in : rdi = L, rsi = R, rcx = hll (nonzero => HLL), rax = F, xmm0 = tiny
 * clobbers rax,rcx,rdi,rsi,r9,r10,r11, xmm0-xmm15
 */
.Lriemann:
	movsd	(%rdi), %xmm1			/* rL */
	movsd	8(%rdi), %xmm2			/* uL */
	movsd	32(%rdi), %xmm3			/* pL */
	movsd	(%rsi), %xmm4			/* rR */
	movsd	8(%rsi), %xmm5			/* uR */
	movsd	32(%rsi), %xmm6			/* pR */
	xorpd	%xmm7, %xmm7

	ucomisd	%xmm0, %xmm1
	jae	.Lrm_c2
	ucomisd	%xmm7, %xmm1
	ja	.Lrm_zero
.Lrm_c2:
	ucomisd	%xmm0, %xmm4
	jae	.Lrm_c3
	ucomisd	%xmm7, %xmm4
	ja	.Lrm_zero
.Lrm_c3:
	ucomisd	%xmm0, %xmm3
	jae	.Lrm_c4
	ucomisd	%xmm7, %xmm3
	ja	.Lrm_zero
.Lrm_c4:
	ucomisd	%xmm0, %xmm6
	jae	.Lrm_ok
	ucomisd	%xmm7, %xmm6
	ja	.Lrm_zero
	jmp	.Lrm_ok
.Lrm_zero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%rax)
	movsd	%xmm0, 8(%rax)
	movsd	%xmm0, 16(%rax)
	movsd	%xmm0, 24(%rax)
	movsd	%xmm0, 32(%rax)
	ret

.Lrm_ok:
	movsd	40(%rdi), %xmm8
	mulsd	%xmm3, %xmm8
	divsd	%xmm1, %xmm8
	sqrtsd	%xmm8, %xmm8			/* cL */
	movsd	40(%rsi), %xmm9
	mulsd	%xmm6, %xmm9
	divsd	%xmm4, %xmm9
	sqrtsd	%xmm9, %xmm9			/* cR */

	movapd	%xmm2, %xmm10
	subsd	%xmm8, %xmm10
	movapd	%xmm5, %xmm11
	subsd	%xmm9, %xmm11
	minsd	%xmm11, %xmm10			/* SL */
	movapd	%xmm2, %xmm12
	addsd	%xmm8, %xmm12
	movapd	%xmm5, %xmm13
	addsd	%xmm9, %xmm13
	maxsd	%xmm13, %xmm12
	movapd	%xmm12, %xmm11			/* SR */

	/* ---- left conserved / flux ---- */
	movsd	8(%rdi), %xmm12
	mulsd	%xmm12, %xmm12
	movsd	16(%rdi), %xmm13
	mulsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm12
	movsd	24(%rdi), %xmm13
	mulsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm12			/* u2L */
	movsd	.Lhalf(%rip), %xmm13
	mulsd	%xmm1, %xmm13
	mulsd	%xmm12, %xmm13
	addsd	48(%rdi), %xmm13		/* UL[4] */
	movsd	%xmm13, oUL+32(%rbp)
	movsd	%xmm1, oUL(%rbp)
	movapd	%xmm1, %xmm14
	mulsd	8(%rdi), %xmm14
	movsd	%xmm14, oUL+8(%rbp)
	movapd	%xmm1, %xmm14
	mulsd	16(%rdi), %xmm14
	movsd	%xmm14, oUL+16(%rbp)
	movapd	%xmm1, %xmm14
	mulsd	24(%rdi), %xmm14
	movsd	%xmm14, oUL+24(%rbp)
	movapd	%xmm1, %xmm14
	mulsd	%xmm2, %xmm14			/* FL[0] */
	movsd	%xmm14, oFL(%rbp)
	movapd	%xmm14, %xmm15
	mulsd	%xmm2, %xmm15
	addsd	%xmm3, %xmm15
	movsd	%xmm15, oFL+8(%rbp)
	movapd	%xmm14, %xmm15
	mulsd	16(%rdi), %xmm15
	movsd	%xmm15, oFL+16(%rbp)
	movapd	%xmm14, %xmm15
	mulsd	24(%rdi), %xmm15
	movsd	%xmm15, oFL+24(%rbp)
	movapd	%xmm13, %xmm15
	addsd	%xmm3, %xmm15
	mulsd	%xmm2, %xmm15
	movsd	%xmm15, oFL+32(%rbp)

	/* ---- right conserved / flux ---- */
	movsd	8(%rsi), %xmm12
	mulsd	%xmm12, %xmm12
	movsd	16(%rsi), %xmm13
	mulsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm12
	movsd	24(%rsi), %xmm13
	mulsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm12			/* u2R */
	movsd	.Lhalf(%rip), %xmm13
	mulsd	%xmm4, %xmm13
	mulsd	%xmm12, %xmm13
	addsd	48(%rsi), %xmm13		/* UR[4] */
	movsd	%xmm13, oUR+32(%rbp)
	movsd	%xmm4, oUR(%rbp)
	movapd	%xmm4, %xmm14
	mulsd	8(%rsi), %xmm14
	movsd	%xmm14, oUR+8(%rbp)
	movapd	%xmm4, %xmm14
	mulsd	16(%rsi), %xmm14
	movsd	%xmm14, oUR+16(%rbp)
	movapd	%xmm4, %xmm14
	mulsd	24(%rsi), %xmm14
	movsd	%xmm14, oUR+24(%rbp)
	movapd	%xmm4, %xmm14
	mulsd	%xmm5, %xmm14			/* FR[0] */
	movsd	%xmm14, oFR(%rbp)
	movapd	%xmm14, %xmm15
	mulsd	%xmm5, %xmm15
	addsd	%xmm6, %xmm15
	movsd	%xmm15, oFR+8(%rbp)
	movapd	%xmm14, %xmm15
	mulsd	16(%rsi), %xmm15
	movsd	%xmm15, oFR+16(%rbp)
	movapd	%xmm14, %xmm15
	mulsd	24(%rsi), %xmm15
	movsd	%xmm15, oFR+24(%rbp)
	movapd	%xmm13, %xmm15
	addsd	%xmm6, %xmm15
	mulsd	%xmm5, %xmm15
	movsd	%xmm15, oFR+32(%rbp)

	testq	%rcx, %rcx
	jz	.Lrm_hllc

	/* ------------------------------ HLL ------------------------------ */
	xorpd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm10
	ja	.Lrm_copyFL
	ucomisd	%xmm0, %xmm11
	jb	.Lrm_copyFR
	movapd	%xmm11, %xmm12
	subsd	%xmm10, %xmm12			/* SR-SL */
	movapd	%xmm11, %xmm13
	mulsd	%xmm10, %xmm13			/* SR*SL */
	xorl	%r9d, %r9d
.Lrm_hll_loop:
	movapd	%xmm11, %xmm14
	mulsd	oFL(%rbp,%r9), %xmm14
	movapd	%xmm10, %xmm15
	mulsd	oFR(%rbp,%r9), %xmm15
	subsd	%xmm15, %xmm14
	movsd	oUR(%rbp,%r9), %xmm15
	subsd	oUL(%rbp,%r9), %xmm15
	mulsd	%xmm13, %xmm15
	addsd	%xmm15, %xmm14
	divsd	%xmm12, %xmm14
	movsd	%xmm14, (%rax,%r9)
	addq	$8, %r9
	cmpq	$40, %r9
	jne	.Lrm_hll_loop
	ret

	/* ------------------------------ HLLC ----------------------------- */
.Lrm_hllc:
	xorpd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm10
	jae	.Lrm_copyFL			/* SL >= 0 */

	movapd	%xmm11, %xmm12
	subsd	%xmm5, %xmm12			/* nR = SR-uR */
	movapd	%xmm10, %xmm13
	subsd	%xmm2, %xmm13			/* nL = SL-uL */
	movapd	%xmm4, %xmm14
	mulsd	%xmm5, %xmm14
	mulsd	%xmm12, %xmm14
	movapd	%xmm1, %xmm15
	mulsd	%xmm2, %xmm15
	mulsd	%xmm13, %xmm15
	subsd	%xmm15, %xmm14
	addsd	%xmm3, %xmm14
	subsd	%xmm6, %xmm14			/* numerator */
	movapd	%xmm4, %xmm15
	mulsd	%xmm12, %xmm15
	movapd	%xmm1, %xmm0
	mulsd	%xmm13, %xmm0
	subsd	%xmm0, %xmm15			/* denominator */
	divsd	%xmm15, %xmm14			/* qs */

	movapd	%xmm1, %xmm15
	mulsd	%xmm13, %xmm15			/* rL*nL */
	movapd	%xmm14, %xmm0
	subsd	%xmm2, %xmm0			/* qs-uL */
	mulsd	%xmm0, %xmm15
	addsd	%xmm3, %xmm15			/* ps */

	xorpd	%xmm0, %xmm0
	ucomisd	%xmm0, %xmm14
	jb	.Lrm_qneg

	/* qs >= 0 : left star state */
	movapd	%xmm10, %xmm0
	subsd	%xmm14, %xmm0			/* dL */
	movsd	oUL(%rbp), %xmm1
	mulsd	%xmm13, %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, oUS(%rbp)
	mulsd	%xmm14, %xmm1
	movsd	%xmm1, oUS+8(%rbp)
	movsd	oUL+16(%rbp), %xmm1
	mulsd	%xmm13, %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, oUS+16(%rbp)
	movsd	oUL+24(%rbp), %xmm1
	mulsd	%xmm13, %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, oUS+24(%rbp)
	movsd	oUL+32(%rbp), %xmm1
	mulsd	%xmm13, %xmm1
	divsd	%xmm0, %xmm1
	mulsd	%xmm14, %xmm15			/* ps*qs */
	mulsd	%xmm2, %xmm3			/* pL*uL */
	subsd	%xmm3, %xmm15
	divsd	%xmm0, %xmm15
	addsd	%xmm15, %xmm1
	movsd	%xmm1, oUS+32(%rbp)
	leaq	oUL(%rbp), %r9
	leaq	oFL(%rbp), %r10
	movapd	%xmm10, %xmm12			/* S = SL */
	jmp	.Lrm_star

.Lrm_qneg:
	ucomisd	%xmm0, %xmm11
	jb	.Lrm_copyFR			/* SR < 0 */
	/* right star state */
	movapd	%xmm11, %xmm0
	subsd	%xmm14, %xmm0			/* dR */
	movsd	oUR(%rbp), %xmm1
	mulsd	%xmm12, %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, oUS(%rbp)
	mulsd	%xmm14, %xmm1
	movsd	%xmm1, oUS+8(%rbp)
	movsd	oUR+16(%rbp), %xmm1
	mulsd	%xmm12, %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, oUS+16(%rbp)
	movsd	oUR+24(%rbp), %xmm1
	mulsd	%xmm12, %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, oUS+24(%rbp)
	movsd	oUR+32(%rbp), %xmm1
	mulsd	%xmm12, %xmm1
	divsd	%xmm0, %xmm1
	mulsd	%xmm14, %xmm15			/* ps*qs */
	mulsd	%xmm5, %xmm6			/* pR*uR */
	subsd	%xmm6, %xmm15
	divsd	%xmm0, %xmm15
	addsd	%xmm15, %xmm1
	movsd	%xmm1, oUS+32(%rbp)
	leaq	oUR(%rbp), %r9
	leaq	oFR(%rbp), %r10
	movapd	%xmm11, %xmm12			/* S = SR */

.Lrm_star:
	xorl	%r11d, %r11d
.Lrm_star_loop:
	movsd	oUS(%rbp,%r11), %xmm1
	subsd	(%r9,%r11), %xmm1
	mulsd	%xmm12, %xmm1
	addsd	(%r10,%r11), %xmm1
	movsd	%xmm1, (%rax,%r11)
	addq	$8, %r11
	cmpq	$40, %r11
	jne	.Lrm_star_loop
	ret

.Lrm_copyFL:
	movsd	oFL(%rbp), %xmm1
	movsd	%xmm1, (%rax)
	movsd	oFL+8(%rbp), %xmm1
	movsd	%xmm1, 8(%rax)
	movsd	oFL+16(%rbp), %xmm1
	movsd	%xmm1, 16(%rax)
	movsd	oFL+24(%rbp), %xmm1
	movsd	%xmm1, 24(%rax)
	movsd	oFL+32(%rbp), %xmm1
	movsd	%xmm1, 32(%rax)
	ret
.Lrm_copyFR:
	movsd	oFR(%rbp), %xmm1
	movsd	%xmm1, (%rax)
	movsd	oFR+8(%rbp), %xmm1
	movsd	%xmm1, 8(%rax)
	movsd	oFR+16(%rbp), %xmm1
	movsd	%xmm1, 16(%rax)
	movsd	oFR+24(%rbp), %xmm1
	movsd	%xmm1, 24(%rax)
	movsd	oFR+32(%rbp), %xmm1
	movsd	%xmm1, 32(%rax)
	ret

	.size	spark_faceflux, .-spark_faceflux

/* ------------------------------- constants ------------------------------ */
	.section	.rodata
	.align	16
.Labs:		.quad	0x7FFFFFFFFFFFFFFF
		.quad	0x7FFFFFFFFFFFFFFF
	.align	8
.Lone:		.quad	0x3FF0000000000000	/* 1.0        */
.Ltwo:		.quad	0x4000000000000000	/* 2.0        */
.Lthree:	.quad	0x4008000000000000	/* 3.0        */
.Lfour:		.quad	0x4010000000000000	/* 4.0        */
.Lhalf:		.quad	0x3FE0000000000000	/* 0.5        */
.Lquarter:	.quad	0x3FD0000000000000	/* 0.25       */
.Lp85:		.quad	0x3FEB333333333333	/* 0.85       */
.Lp75:		.quad	0x3FE8000000000000	/* 0.75       */
.Lden10:	.quad	0x3FB9999999999998	/* 0.85-0.75  */
.Le99:		.quad	0x2B617F7D4ED8C33E	/* 1e-99      */
.Lc1em36:	.quad	0x38754484932D2E72	/* 1e-36      */
.Lc1312:	.quad	0x3FF1555555555555	/* 13.0/12.0  */
.Lp1:		.quad	0x3FB999999999999A	/* 0.1        */
.Lp6:		.quad	0x3FE3333333333333	/* 0.6        */
.Lp3:		.quad	0x3FD3333333333333	/* 0.3        */
.Lc13:		.quad	0x3FD5555555555555	/* 2.0/6.0    */
.Lc56:		.quad	0x3FEAAAAAAAAAAAAB	/* 5.0/6.0    */
.Lc116:		.quad	0x3FFD555555555555	/* 11.0/6.0   */
.Lcm76:		.quad	0xBFF2AAAAAAAAAAAB	/* -7.0/6.0   */
.Lcm16:		.quad	0xBFC5555555555555	/* -1.0/6.0   */

	.section	.note.GNU-stack,"",@progbits
