/* ni_faceflux : WENO-Z reconstruction + HLLC/HLL Riemann solver
 * x86-64 System V, AT&T syntax, SSE2/AVX/AVX2 (no AVX-512)
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *   rdi=n  rsi=q  rdx=shock  rcx=hybrid  r8=flux
 *   xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc
 */

	.text

/* ---------------- stack frame layout (offsets from %rbp) --------------- */
	.set	PREVP,  -128		/* 7 doubles */
	.set	QMb,    -192		/* 7 doubles */
	.set	QPb,    -256		/* 7 doubles */
	.set	ULb,    -320		/* 5 doubles */
	.set	URb,    -368
	.set	FLb,    -416
	.set	FRb,    -464
	.set	USb,    -512
	.set	UAb,    -560
	.set	UBb,    -608
	.set	TINYv,  -616
	.set	SMALLD, -624
	.set	SMALLP, -632
	.set	CVISCv, -640
	.set	NV,     -648
	.set	QV,     -656
	.set	SHOCKV, -664
	.set	HYBV,   -672
	.set	FLUXV,  -680
	.set	CVFLG,  -688
	.set	SLv,    -696
	.set	SRv,    -704
	.set	YS,     -1024		/* 8 ymm scratch slots */

/* ---------------------------------------------------------------------- */
/* reconstruct, 4 components at a time (\off = 8*first component)         */
/* in : %r12 = &Q(i,0) ; %ymm14 = f ; %ymm15 = 1-f                        */
/* out: qm[], qp[] at QMb+\off , QPb+\off                                 */
/* ---------------------------------------------------------------------- */
.macro	RECON off
	vmovupd	(-112+\off)(%r12), %ymm0	/* s0 */
	vmovupd	(-56+\off)(%r12), %ymm1		/* s1 */
	vmovupd	(0+\off)(%r12), %ymm2		/* s2 */
	vmovupd	(56+\off)(%r12), %ymm3		/* s3 */
	vmovupd	(112+\off)(%r12), %ymm4		/* s4 */

	/* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
	vmulpd	vC2(%rip), %ymm0, %ymm8
	vmulpd	vC7(%rip), %ymm1, %ymm9
	vsubpd	%ymm9, %ymm8, %ymm8
	vmulpd	vC11(%rip), %ymm2, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm8
	vdivpd	vC6(%rip), %ymm8, %ymm8
	vmovupd	%ymm8, (YS+0)(%rbp)
	/* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
	vmulpd	vC5(%rip), %ymm2, %ymm8
	vsubpd	%ymm1, %ymm8, %ymm8
	vmulpd	vC2(%rip), %ymm3, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm8
	vdivpd	vC6(%rip), %ymm8, %ymm8
	vmovupd	%ymm8, (YS+32)(%rbp)
	/* cp3 = (2*s2 + 5*s3 - s4)/6 */
	vmulpd	vC2(%rip), %ymm2, %ymm8
	vmulpd	vC5(%rip), %ymm3, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm8
	vsubpd	%ymm4, %ymm8, %ymm8
	vdivpd	vC6(%rip), %ymm8, %ymm8
	vmovupd	%ymm8, (YS+64)(%rbp)
	/* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
	vmulpd	vC5(%rip), %ymm1, %ymm8
	vsubpd	%ymm0, %ymm8, %ymm8
	vmulpd	vC2(%rip), %ymm2, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm8
	vdivpd	vC6(%rip), %ymm8, %ymm8
	vmovupd	%ymm8, (YS+96)(%rbp)
	/* cm2 = (2*s1 + 5*s2 - s3)/6 */
	vmulpd	vC2(%rip), %ymm1, %ymm8
	vmulpd	vC5(%rip), %ymm2, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm8
	vsubpd	%ymm3, %ymm8, %ymm8
	vdivpd	vC6(%rip), %ymm8, %ymm8
	vmovupd	%ymm8, (YS+128)(%rbp)
	/* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
	vmulpd	vC11(%rip), %ymm2, %ymm8
	vmulpd	vC7(%rip), %ymm3, %ymm9
	vsubpd	%ymm9, %ymm8, %ymm8
	vmulpd	vC2(%rip), %ymm4, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm8
	vdivpd	vC6(%rip), %ymm8, %ymm8
	vmovupd	%ymm8, (YS+160)(%rbp)

	/* b1 */
	vmulpd	vC2(%rip), %ymm1, %ymm8
	vsubpd	%ymm8, %ymm0, %ymm8
	vaddpd	%ymm2, %ymm8, %ymm8
	vmulpd	%ymm8, %ymm8, %ymm8
	vmulpd	vC13(%rip), %ymm8, %ymm8
	vmulpd	vC4(%rip), %ymm1, %ymm9
	vsubpd	%ymm9, %ymm0, %ymm9
	vmulpd	vC3(%rip), %ymm2, %ymm10
	vaddpd	%ymm10, %ymm9, %ymm9
	vmulpd	%ymm9, %ymm9, %ymm9
	vmulpd	vCQ(%rip), %ymm9, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm5
	/* b2 */
	vmulpd	vC2(%rip), %ymm2, %ymm8
	vsubpd	%ymm8, %ymm1, %ymm8
	vaddpd	%ymm3, %ymm8, %ymm8
	vmulpd	%ymm8, %ymm8, %ymm8
	vmulpd	vC13(%rip), %ymm8, %ymm8
	vsubpd	%ymm3, %ymm1, %ymm9
	vmulpd	%ymm9, %ymm9, %ymm9
	vmulpd	vCQ(%rip), %ymm9, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm6
	/* b3 */
	vmulpd	vC2(%rip), %ymm3, %ymm8
	vsubpd	%ymm8, %ymm2, %ymm8
	vaddpd	%ymm4, %ymm8, %ymm8
	vmulpd	%ymm8, %ymm8, %ymm8
	vmulpd	vC13(%rip), %ymm8, %ymm8
	vmulpd	vC3(%rip), %ymm2, %ymm9
	vmulpd	vC4(%rip), %ymm3, %ymm10
	vsubpd	%ymm10, %ymm9, %ymm9
	vaddpd	%ymm4, %ymm9, %ymm9
	vmulpd	%ymm9, %ymm9, %ymm9
	vmulpd	vCQ(%rip), %ymm9, %ymm9
	vaddpd	%ymm9, %ymm8, %ymm7

	/* tau = |b1 - b3| */
	vsubpd	%ymm7, %ymm5, %ymm8
	vandpd	vABS(%rip), %ymm8, %ymm8
	/* b = 1 + tau/(b + 1e-36) */
	vaddpd	vE36(%rip), %ymm5, %ymm9
	vdivpd	%ymm9, %ymm8, %ymm9
	vaddpd	vONE(%rip), %ymm9, %ymm5
	vaddpd	vE36(%rip), %ymm6, %ymm10
	vdivpd	%ymm10, %ymm8, %ymm10
	vaddpd	vONE(%rip), %ymm10, %ymm6
	vaddpd	vE36(%rip), %ymm7, %ymm11
	vdivpd	%ymm11, %ymm8, %ymm11
	vaddpd	vONE(%rip), %ymm11, %ymm7

	/* up : w = .1,.6,.3 */
	vmulpd	vP1(%rip), %ymm5, %ymm8
	vmulpd	vP6(%rip), %ymm6, %ymm9
	vmulpd	vP3(%rip), %ymm7, %ymm10
	vaddpd	%ymm9, %ymm8, %ymm11
	vaddpd	%ymm10, %ymm11, %ymm11
	vdivpd	%ymm11, %ymm8, %ymm8
	vdivpd	%ymm11, %ymm9, %ymm9
	vdivpd	%ymm11, %ymm10, %ymm10
	vmulpd	(YS+0)(%rbp), %ymm8, %ymm8
	vmulpd	(YS+32)(%rbp), %ymm9, %ymm9
	vmulpd	(YS+64)(%rbp), %ymm10, %ymm10
	vaddpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm10, %ymm8, %ymm12
	/* um : w = .3,.6,.1 */
	vmulpd	vP3(%rip), %ymm5, %ymm8
	vmulpd	vP6(%rip), %ymm6, %ymm9
	vmulpd	vP1(%rip), %ymm7, %ymm10
	vaddpd	%ymm9, %ymm8, %ymm11
	vaddpd	%ymm10, %ymm11, %ymm11
	vdivpd	%ymm11, %ymm8, %ymm8
	vdivpd	%ymm11, %ymm9, %ymm9
	vdivpd	%ymm11, %ymm10, %ymm10
	vmulpd	(YS+96)(%rbp), %ymm8, %ymm8
	vmulpd	(YS+128)(%rbp), %ymm9, %ymm9
	vmulpd	(YS+160)(%rbp), %ymm10, %ymm10
	vaddpd	%ymm9, %ymm8, %ymm8
	vaddpd	%ymm10, %ymm8, %ymm13

	/* flattening blend */
	vmulpd	%ymm15, %ymm2, %ymm8		/* (1-f)*s2 */
	vmulpd	%ymm14, %ymm13, %ymm13
	vaddpd	%ymm8, %ymm13, %ymm13		/* um */
	vmulpd	%ymm14, %ymm12, %ymm12
	vaddpd	%ymm8, %ymm12, %ymm12		/* up */

	/* monotonicity drop */
	vsubpd	%ymm2, %ymm12, %ymm9
	vsubpd	%ymm13, %ymm2, %ymm10
	vmulpd	%ymm10, %ymm9, %ymm9
	vxorpd	%ymm11, %ymm11, %ymm11
	vcmppd	$2, %ymm11, %ymm9, %ymm9
	vblendvpd %ymm9, %ymm2, %ymm13, %ymm13
	vblendvpd %ymm9, %ymm2, %ymm12, %ymm12

	vmovupd	%ymm13, (QMb+\off)(%rbp)
	vmovupd	%ymm12, (QPb+\off)(%rbp)
.endm

/* ---------------------------------------------------------------------- */
/* cons() + phys() from a primitive state at \qb(%rbp)                    */
/* ---------------------------------------------------------------------- */
.macro	CONSPHYS qb, ub, fb
	vmovsd	(\qb+0)(%rbp), %xmm0		/* dens */
	vmovsd	(\qb+8)(%rbp), %xmm1		/* velx */
	vmovsd	(\qb+16)(%rbp), %xmm2
	vmovsd	(\qb+24)(%rbp), %xmm3
	vmovsd	%xmm0, (\ub+0)(%rbp)
	vmulsd	%xmm0, %xmm1, %xmm4
	vmovsd	%xmm4, (\ub+8)(%rbp)
	vmulsd	%xmm0, %xmm2, %xmm5
	vmovsd	%xmm5, (\ub+16)(%rbp)
	vmulsd	%xmm0, %xmm3, %xmm6
	vmovsd	%xmm6, (\ub+24)(%rbp)
	vmulsd	%xmm1, %xmm1, %xmm7
	vmulsd	%xmm2, %xmm2, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm3, %xmm3, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	sHALF(%rip), %xmm0, %xmm8
	vmulsd	%xmm7, %xmm8, %xmm8
	vaddsd	(\qb+48)(%rbp), %xmm8, %xmm8	/* u4 */
	vmovsd	%xmm8, (\ub+32)(%rbp)
	vmovsd	(\qb+32)(%rbp), %xmm9		/* pres */
	vmulsd	%xmm1, %xmm0, %xmm10
	vmovsd	%xmm10, (\fb+0)(%rbp)
	vmulsd	%xmm1, %xmm4, %xmm10
	vaddsd	%xmm9, %xmm10, %xmm10
	vmovsd	%xmm10, (\fb+8)(%rbp)
	vmulsd	%xmm1, %xmm5, %xmm10
	vmovsd	%xmm10, (\fb+16)(%rbp)
	vmulsd	%xmm1, %xmm6, %xmm10
	vmovsd	%xmm10, (\fb+24)(%rbp)
	vaddsd	%xmm9, %xmm8, %xmm10
	vmulsd	%xmm1, %xmm10, %xmm10
	vmovsd	%xmm10, (\fb+32)(%rbp)
.endm

/* cons() from a state in the q array: base register \br , displacement \d */
.macro	CONSQ br, d, ub
	vmovsd	(\d+0)(\br), %xmm0
	vmovsd	(\d+8)(\br), %xmm1
	vmovsd	(\d+16)(\br), %xmm2
	vmovsd	(\d+24)(\br), %xmm3
	vmovsd	%xmm0, (\ub+0)(%rbp)
	vmulsd	%xmm0, %xmm1, %xmm4
	vmovsd	%xmm4, (\ub+8)(%rbp)
	vmulsd	%xmm0, %xmm2, %xmm4
	vmovsd	%xmm4, (\ub+16)(%rbp)
	vmulsd	%xmm0, %xmm3, %xmm4
	vmovsd	%xmm4, (\ub+24)(%rbp)
	vmulsd	%xmm1, %xmm1, %xmm5
	vmulsd	%xmm2, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm3, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	sHALF(%rip), %xmm0, %xmm6
	vmulsd	%xmm5, %xmm6, %xmm6
	vaddsd	(\d+48)(\br), %xmm6, %xmm6
	vmovsd	%xmm6, (\ub+32)(%rbp)
.endm

/* star state.  in: xmm5=bound  xmm6=contact  xmm7=pstar */
.macro	STAR qb, ub
	vmovsd	(\qb+8)(%rbp), %xmm0		/* un */
	vsubsd	%xmm0, %xmm5, %xmm1		/* numer */
	vsubsd	%xmm6, %xmm5, %xmm2		/* denom */
	vmovsd	(\qb+0)(%rbp), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vdivsd	%xmm2, %xmm3, %xmm3		/* us0 */
	vmovsd	%xmm3, (USb+0)(%rbp)
	vmulsd	%xmm6, %xmm3, %xmm4
	vmovsd	%xmm4, (USb+8)(%rbp)
	vmovsd	(\ub+16)(%rbp), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vdivsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, (USb+16)(%rbp)
	vmovsd	(\ub+24)(%rbp), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vdivsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, (USb+24)(%rbp)
	vmovsd	(\ub+32)(%rbp), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmulsd	%xmm6, %xmm7, %xmm8
	vaddsd	%xmm8, %xmm4, %xmm4
	vmovsd	(\qb+32)(%rbp), %xmm8
	vmulsd	%xmm0, %xmm8, %xmm8
	vsubsd	%xmm8, %xmm4, %xmm4
	vdivsd	%xmm2, %xmm4, %xmm4
	vmovsd	%xmm4, (USb+32)(%rbp)
.endm

/* ---------------------------------------------------------------------- */
	.p2align 4
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$1104, %rsp

	movq	%rdi, NV(%rbp)
	movq	%rsi, QV(%rbp)
	movq	%rdx, SHOCKV(%rbp)
	movq	%rcx, HYBV(%rbp)
	movq	%r8, FLUXV(%rbp)
	vmovsd	%xmm0, TINYv(%rbp)
	vmovsd	%xmm1, SMALLD(%rbp)
	vmovsd	%xmm2, SMALLP(%rbp)
	vmovsd	%xmm3, CVISCv(%rbp)

	vxorpd	%xmm4, %xmm4, %xmm4
	xorl	%eax, %eax
	vucomisd %xmm4, %xmm3
	setne	%al
	movq	%rax, CVFLG(%rbp)

	movq	%rdi, %r14			/* n */
	movq	%rsi, %rbx			/* q */
	movq	$-1, %r13			/* c */

/* =============================== main loop ============================ */
.Lcell:
	leaq	3(%r13), %rax
	imulq	$56, %rax, %rax
	leaq	(%rbx,%rax), %r12		/* p = &Q(c,0) */

/* ------------------------------ flattening ---------------------------- */
	vmovsd	88(%r12), %xmm0			/* Q(i+1,PRES) */
	vsubsd	-24(%r12), %xmm0, %xmm0		/* - Q(i-1,PRES) */
	vandpd	vABS(%rip), %xmm0, %xmm0	/* dp */
	vmovsd	144(%r12), %xmm1		/* Q(i+2,PRES) */
	vsubsd	-80(%r12), %xmm1, %xmm1
	vandpd	vABS(%rip), %xmm1, %xmm1	/* dp2 */
	vmaxsd	sE99(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* b */
	vmovsd	40(%r12), %xmm3			/* gamc */
	vmulsd	32(%r12), %xmm3, %xmm3
	vdivsd	%xmm3, %xmm0, %xmm3		/* z */
	vmovsd	s085(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vdivsd	s010(%rip), %xmm4, %xmm4
	vminsd	sONE(%rip), %xmm4, %xmm4
	vmaxsd	sZERO(%rip), %xmm4, %xmm4	/* a */
	vmovsd	sONE(%rip), %xmm0		/* f = 1 */
	vmovsd	64(%r12), %xmm5			/* Q(i+1,VELX) */
	vcomisd	8(%r12), %xmm5
	jae	.Lnoflat
	vmovsd	s075(%rip), %xmm6
	vsubsd	%xmm3, %xmm6, %xmm6
	vdivsd	s050(%rip), %xmm6, %xmm6
	vminsd	sONE(%rip), %xmm6, %xmm6	/* fz */
	vmaxsd	%xmm6, %xmm4, %xmm0		/* max(a,fz) */
.Lnoflat:
	vminsd	sONE(%rip), %xmm0, %xmm0
	vbroadcastsd %xmm0, %ymm14		/* f */
	vmovsd	sONE(%rip), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vbroadcastsd %xmm1, %ymm15		/* 1-f */

/* ----------------------------- reconstruct ---------------------------- */
	RECON	0
	RECON	24

	vmovsd	(QMb+0)(%rbp), %xmm0
	vmaxsd	SMALLD(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, (QMb+0)(%rbp)
	vmovsd	(QMb+32)(%rbp), %xmm0
	vmaxsd	SMALLP(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, (QMb+32)(%rbp)
	vmovsd	(QPb+0)(%rbp), %xmm0
	vmaxsd	SMALLD(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, (QPb+0)(%rbp)
	vmovsd	(QPb+32)(%rbp), %xmm0
	vmaxsd	SMALLP(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, (QPb+32)(%rbp)

	testq	%r13, %r13
	js	.Lshift				/* c < 0 : no face yet */

/* --------------------------- face flux at c --------------------------- */
	movq	FLUXV(%rbp), %r15
	movq	%r13, %rax
	imulq	$40, %rax, %rax
	addq	%rax, %r15			/* F = flux + 5*c */

	/* hll = hybrid && (shock[c] || shock[c+1]) */
	xorl	%edx, %edx
	cmpq	$0, HYBV(%rbp)
	je	.Lhfdone
	movq	SHOCKV(%rbp), %rcx
	movq	(%rcx,%r13,8), %rax
	orq	8(%rcx,%r13,8), %rax
	jz	.Lhfdone
	movl	$1, %edx
.Lhfdone:

	/* small-state test */
	vmovsd	(PREVP+0)(%rbp), %xmm0
	vminsd	(QMb+0)(%rbp), %xmm0, %xmm0
	vminsd	(PREVP+32)(%rbp), %xmm0, %xmm0
	vminsd	(QMb+32)(%rbp), %xmm0, %xmm0
	vcomisd	TINYv(%rbp), %xmm0
	jb	.Lzeroflux

	/* sound speeds and wave bounds */
	vmovsd	(PREVP+40)(%rbp), %xmm1
	vmulsd	(PREVP+32)(%rbp), %xmm1, %xmm1
	vdivsd	(PREVP+0)(%rbp), %xmm1, %xmm1
	vsqrtsd	%xmm1, %xmm1, %xmm1		/* al */
	vmovsd	(QMb+40)(%rbp), %xmm2
	vmulsd	(QMb+32)(%rbp), %xmm2, %xmm2
	vdivsd	(QMb+0)(%rbp), %xmm2, %xmm2
	vsqrtsd	%xmm2, %xmm2, %xmm2		/* ar */
	vmovsd	(PREVP+8)(%rbp), %xmm3
	vmovsd	(QMb+8)(%rbp), %xmm4
	vsubsd	%xmm1, %xmm3, %xmm5
	vsubsd	%xmm2, %xmm4, %xmm6
	vminsd	%xmm6, %xmm5, %xmm5		/* sl */
	vmovsd	%xmm5, SLv(%rbp)
	vaddsd	%xmm1, %xmm3, %xmm7
	vaddsd	%xmm2, %xmm4, %xmm8
	vmaxsd	%xmm8, %xmm7, %xmm7		/* sr */
	vmovsd	%xmm7, SRv(%rbp)

	CONSPHYS PREVP, ULb, FLb
	CONSPHYS QMb,   URb, FRb

	vmovsd	SLv(%rbp), %xmm5
	vmovsd	SRv(%rbp), %xmm7
	vxorpd	%xmm0, %xmm0, %xmm0

	testl	%edx, %edx
	jnz	.Lhll

/* ------------------------------- HLLC --------------------------------- */
	vcomisd	%xmm0, %xmm5
	jae	.Lcopyfl			/* sl >= 0 */
	vcomisd	%xmm0, %xmm7
	jb	.Lcopyfr			/* sr <  0 */

	/* lm, rm, contact, pstar */
	vmovsd	(PREVP+8)(%rbp), %xmm1		/* Lvx */
	vsubsd	%xmm1, %xmm5, %xmm2
	vmulsd	(PREVP+0)(%rbp), %xmm2, %xmm2	/* lm */
	vmovsd	(QMb+8)(%rbp), %xmm3		/* Rvx */
	vsubsd	%xmm3, %xmm7, %xmm4
	vmulsd	(QMb+0)(%rbp), %xmm4, %xmm4	/* rm */
	vmulsd	%xmm3, %xmm4, %xmm8		/* rm*Rvx */
	vmulsd	%xmm1, %xmm2, %xmm9		/* lm*Lvx */
	vsubsd	%xmm9, %xmm8, %xmm8
	vaddsd	(PREVP+32)(%rbp), %xmm8, %xmm8
	vsubsd	(QMb+32)(%rbp), %xmm8, %xmm8
	vsubsd	%xmm2, %xmm4, %xmm9		/* rm-lm */
	vdivsd	%xmm9, %xmm8, %xmm6		/* contact */
	vsubsd	%xmm1, %xmm6, %xmm10
	vmulsd	%xmm2, %xmm10, %xmm10
	vaddsd	(PREVP+32)(%rbp), %xmm10, %xmm7	/* pstar */

	vcomisd	%xmm0, %xmm6
	jb	.Lstarright
	/* left star state : bound = sl */
	STAR	PREVP, ULb
	vmovsd	SLv(%rbp), %xmm5
	xorl	%eax, %eax
.Lsl1:
	vmovsd	(USb)(%rbp,%rax), %xmm0
	vsubsd	(ULb)(%rbp,%rax), %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vaddsd	(FLb)(%rbp,%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jb	.Lsl1
	jmp	.Lvisc

.Lstarright:
	vmovsd	SRv(%rbp), %xmm5		/* bound = sr */
	STAR	QMb, URb
	vmovsd	SRv(%rbp), %xmm5
	xorl	%eax, %eax
.Lsr1:
	vmovsd	(USb)(%rbp,%rax), %xmm0
	vsubsd	(URb)(%rbp,%rax), %xmm0, %xmm0
	vmulsd	%xmm5, %xmm0, %xmm0
	vaddsd	(FRb)(%rbp,%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jb	.Lsr1
	jmp	.Lvisc

/* -------------------------------- HLL --------------------------------- */
.Lhll:
	vcomisd	%xmm0, %xmm5
	ja	.Lcopyfl			/* sl > 0 */
	vcomisd	%xmm0, %xmm7
	jb	.Lcopyfr			/* sr < 0 */
	vsubsd	%xmm5, %xmm7, %xmm8		/* sr-sl */
	vmulsd	%xmm5, %xmm7, %xmm9		/* sr*sl */
	xorl	%eax, %eax
.Lhllavg:
	vmovsd	(FLb)(%rbp,%rax), %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	(FRb)(%rbp,%rax), %xmm1
	vmulsd	%xmm5, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	(URb)(%rbp,%rax), %xmm1
	vsubsd	(ULb)(%rbp,%rax), %xmm1, %xmm1
	vmulsd	%xmm9, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vdivsd	%xmm8, %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jb	.Lhllavg
	jmp	.Lvisc

.Lcopyfl:
	vmovupd	FLb(%rbp), %ymm0
	vmovupd	%ymm0, (%r15)
	vmovsd	(FLb+32)(%rbp), %xmm1
	vmovsd	%xmm1, 32(%r15)
	jmp	.Lvisc

.Lcopyfr:
	vmovupd	FRb(%rbp), %ymm0
	vmovupd	%ymm0, (%r15)
	vmovsd	(FRb+32)(%rbp), %xmm1
	vmovsd	%xmm1, 32(%r15)
	jmp	.Lvisc

.Lzeroflux:
	vxorpd	%ymm0, %ymm0, %ymm0
	vmovupd	%ymm0, (%r15)
	vmovsd	%xmm0, 32(%r15)

/* --------------------------- artificial viscosity --------------------- */
.Lvisc:
	cmpq	$0, CVFLG(%rbp)
	je	.Lshift
	vmovsd	-48(%r12), %xmm0		/* Q(c-1,VELX) */
	vsubsd	8(%r12), %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	CVISCv(%rbp), %xmm0, %xmm11	/* nu */
	CONSQ	%r12, -56, UAb
	CONSQ	%r12, 0, UBb
	xorl	%eax, %eax
.Lviscl:
	vmovsd	(UAb)(%rbp,%rax), %xmm0
	vsubsd	(UBb)(%rbp,%rax), %xmm0, %xmm0
	vmulsd	%xmm11, %xmm0, %xmm0
	vaddsd	(%r15,%rax), %xmm0, %xmm0
	vmovsd	%xmm0, (%r15,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jb	.Lviscl

/* ------------------------------ prevp = qp ---------------------------- */
.Lshift:
	vmovupd	QPb(%rbp), %ymm0
	vmovupd	%ymm0, PREVP(%rbp)
	vmovupd	(QPb+24)(%rbp), %ymm0
	vmovupd	%ymm0, (PREVP+24)(%rbp)

	incq	%r13
	cmpq	%r14, %r13
	jle	.Lcell

	vzeroupper
	addq	$1104, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	ni_faceflux, .-ni_faceflux

/* ============================== constants ============================= */
	.section .rodata
	.align	32
vC2:	.double	2.0, 2.0, 2.0, 2.0
vC3:	.double	3.0, 3.0, 3.0, 3.0
vC4:	.double	4.0, 4.0, 4.0, 4.0
vC5:	.double	5.0, 5.0, 5.0, 5.0
vC6:	.double	6.0, 6.0, 6.0, 6.0
vC7:	.double	7.0, 7.0, 7.0, 7.0
vC11:	.double	11.0, 11.0, 11.0, 11.0
vCQ:	.double	0.25, 0.25, 0.25, 0.25
vC13:	.quad	0x3FF1555555555555, 0x3FF1555555555555
	.quad	0x3FF1555555555555, 0x3FF1555555555555
vE36:	.double	1e-36, 1e-36, 1e-36, 1e-36
vONE:	.double	1.0, 1.0, 1.0, 1.0
vP1:	.double	0.1, 0.1, 0.1, 0.1
vP3:	.double	0.3, 0.3, 0.3, 0.3
vP6:	.double	0.6, 0.6, 0.6, 0.6
vABS:	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
sHALF:	.double	0.5
sONE:	.double	1.0
sZERO:	.double	0.0
s085:	.double	0.85
s010:	.double	0.10
s075:	.double	0.75
s050:	.double	0.50
sE99:	.double	1e-99

	.section .note.GNU-stack,"",@progbits
