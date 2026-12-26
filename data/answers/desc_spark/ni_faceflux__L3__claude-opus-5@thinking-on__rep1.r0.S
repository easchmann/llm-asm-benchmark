/* ni_faceflux : WENO-Z reconstruction + HLL/HLLC Riemann solver + artificial viscosity
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres, double cvisc,
 *                  double *flux)
 * SysV AMD64:  rdi=n rsi=q rdx=shock rcx=hybrid
 *              xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc  r8=flux
 *
 * stack frame (relative to %rsp after prologue):
 *    0   prevR[7]   right-face state of cell c-1
 *   64   curL[7]    left-face  state of cell c
 *  128   curR[7]    right-face state of cell c
 *  192   UL[5]  232 UR[5]  272 FL[5]  312 FR[5]
 *  352   tiny  360 smalldens  368 smallpres  376 cvisc  416 hybrid
 *  432   scratch  440 scratch  448 aL  456 aR
 *  480   consA[5] 520 consB[5]
 */
	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

/* ---- conserved vector + physical flux + sound speed of one face state ---- */
	.macro	SIDE sb, ub, fb, asl
	vmovsd	\sb+0(%rsp), %xmm0		/* rho */
	vmovsd	\sb+8(%rsp), %xmm1		/* u   */
	vmovsd	\sb+16(%rsp), %xmm2		/* v   */
	vmovsd	\sb+24(%rsp), %xmm3		/* w   */
	vmovsd	\sb+32(%rsp), %xmm4		/* p   */
	vmovsd	\sb+40(%rsp), %xmm5		/* g   */
	vmovsd	\sb+48(%rsp), %xmm6		/* ei  */
	vmovsd	%xmm0, \ub+0(%rsp)
	vmulsd	%xmm1, %xmm0, %xmm7
	vmovsd	%xmm7, \ub+8(%rsp)
	vmulsd	%xmm2, %xmm0, %xmm8
	vmovsd	%xmm8, \ub+16(%rsp)
	vmulsd	%xmm3, %xmm0, %xmm9
	vmovsd	%xmm9, \ub+24(%rsp)
	vmulsd	%xmm1, %xmm1, %xmm10
	vmulsd	%xmm2, %xmm2, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	vmulsd	%xmm3, %xmm3, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10		/* u^2+v^2+w^2 */
	vmulsd	CHALF(%rip), %xmm0, %xmm11
	vmulsd	%xmm10, %xmm11, %xmm11
	vaddsd	%xmm6, %xmm11, %xmm11		/* E */
	vmovsd	%xmm11, \ub+32(%rsp)
	vmovsd	%xmm7, \fb+0(%rsp)		/* rho u */
	vmulsd	%xmm1, %xmm7, %xmm12
	vaddsd	%xmm4, %xmm12, %xmm12
	vmovsd	%xmm12, \fb+8(%rsp)
	vmulsd	%xmm1, %xmm8, %xmm12
	vmovsd	%xmm12, \fb+16(%rsp)
	vmulsd	%xmm1, %xmm9, %xmm12
	vmovsd	%xmm12, \fb+24(%rsp)
	vaddsd	%xmm4, %xmm11, %xmm12
	vmulsd	%xmm1, %xmm12, %xmm12
	vmovsd	%xmm12, \fb+32(%rsp)
	vmulsd	%xmm4, %xmm5, %xmm12		/* g*p */
	vdivsd	%xmm0, %xmm12, %xmm12
	vsqrtsd	%xmm12, %xmm12, %xmm12
	vmovsd	%xmm12, \asl(%rsp)
	.endm

/* ---- conserved vector of a raw cell of q (base %r13 + off) ---- */
	.macro	CONSV off, dst
	vmovsd	\off+0(%r13), %xmm3
	vmovsd	\off+8(%r13), %xmm4
	vmovsd	\off+16(%r13), %xmm5
	vmovsd	\off+24(%r13), %xmm6
	vmovsd	\off+48(%r13), %xmm7
	vmovsd	%xmm3, \dst+0(%rsp)
	vmulsd	%xmm4, %xmm3, %xmm8
	vmovsd	%xmm8, \dst+8(%rsp)
	vmulsd	%xmm5, %xmm3, %xmm8
	vmovsd	%xmm8, \dst+16(%rsp)
	vmulsd	%xmm6, %xmm3, %xmm8
	vmovsd	%xmm8, \dst+24(%rsp)
	vmulsd	%xmm4, %xmm4, %xmm9
	vmulsd	%xmm5, %xmm5, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vmulsd	%xmm6, %xmm6, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vmulsd	CHALF(%rip), %xmm3, %xmm10
	vmulsd	%xmm9, %xmm10, %xmm10
	vaddsd	%xmm7, %xmm10, %xmm10
	vmovsd	%xmm10, \dst+32(%rsp)
	.endm

/* ---- copy 5 doubles from frame offset b to the current face ---- */
	.macro	COPY5 b
	vmovupd	\b+0(%rsp), %ymm0
	vmovupd	%ymm0, (%r15)
	vmovsd	\b+32(%rsp), %xmm0
	vmovsd	%xmm0, 32(%r15)
	.endm

ni_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$584, %rsp

	movq	%rdi, %r12			/* n */
	movq	%rdx, %rbp			/* shock */
	movq	%rcx, 416(%rsp)			/* hybrid */
	vmovsd	%xmm0, 352(%rsp)		/* tiny */
	vmovsd	%xmm1, 360(%rsp)		/* smalldens */
	vmovsd	%xmm2, 368(%rsp)		/* smallpres */
	vmovsd	%xmm3, 376(%rsp)		/* cvisc */
	movq	%r8, %r15			/* out pointer, face 0 */
	leaq	112(%rsi), %r13			/* &q[cell -1][0] */
	movq	$-1, %rbx			/* c = -1 */

/* =================== loop over cells c = -1 .. n =================== */
.Lcellloop:
/* ---------------- step 1 : flattening coefficient ---------------- */
	vmovsd	88(%r13), %xmm0			/* p[c+1] */
	vsubsd	-24(%r13), %xmm0, %xmm0		/* - p[c-1] */
	vandpd	CABS(%rip), %xmm0, %xmm0	/* d */
	vmovsd	144(%r13), %xmm1		/* p[c+2] */
	vsubsd	-80(%r13), %xmm1, %xmm1		/* - p[c-2] */
	vandpd	CABS(%rip), %xmm1, %xmm1
	vmaxsd	CE99(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* b */
	vmovsd	40(%r13), %xmm3			/* gamma */
	vmulsd	32(%r13), %xmm3, %xmm3		/* gamma*p */
	vdivsd	%xmm3, %xmm0, %xmm3		/* z */
	vmovsd	CONE(%rip), %xmm15		/* default coefficient 1 */
	vmovsd	64(%r13), %xmm4			/* u[c+1] */
	vcomisd	8(%r13), %xmm4			/* vs u[c] */
	jae	.Lflatdone
	vmovsd	C085(%rip), %xmm5
	vsubsd	%xmm2, %xmm5, %xmm5
	vdivsd	C010(%rip), %xmm5, %xmm5
	vxorpd	%xmm6, %xmm6, %xmm6
	vmaxsd	%xmm6, %xmm5, %xmm5
	vminsd	%xmm15, %xmm5, %xmm5		/* clamp01 */
	vmovsd	C075(%rip), %xmm7
	vsubsd	%xmm3, %xmm7, %xmm7
	vdivsd	C050(%rip), %xmm7, %xmm7
	vminsd	%xmm15, %xmm7, %xmm7		/* cap at 1 */
	vmaxsd	%xmm7, %xmm5, %xmm5
	vminsd	%xmm15, %xmm5, %xmm15
.Lflatdone:
	vmovsd	CONE(%rip), %xmm14
	vsubsd	%xmm15, %xmm14, %xmm14		/* 1 - coefficient */

/* ---------------- step 2 : reconstruction, 7 variables ---------------- */
	xorl	%r14d, %r14d
.Lvarloop:
	vmovsd	-112(%r13,%r14), %xmm0		/* s0 */
	vmovsd	-56(%r13,%r14), %xmm1		/* s1 */
	vmovsd	(%r13,%r14), %xmm2		/* s2 */
	vmovsd	56(%r13,%r14), %xmm3		/* s3 */
	vmovsd	112(%r13,%r14), %xmm4		/* s4 */
	/* b1 */
	vaddsd	%xmm1, %xmm1, %xmm8		/* 2 s1 */
	vsubsd	%xmm8, %xmm0, %xmm9
	vaddsd	%xmm2, %xmm9, %xmm9
	vmulsd	%xmm9, %xmm9, %xmm9
	vmulsd	C1312(%rip), %xmm9, %xmm5
	vaddsd	%xmm8, %xmm8, %xmm10		/* 4 s1 */
	vsubsd	%xmm10, %xmm0, %xmm10
	vmulsd	C3(%rip), %xmm2, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	vmulsd	%xmm10, %xmm10, %xmm10
	vmulsd	C025(%rip), %xmm10, %xmm10
	vaddsd	%xmm10, %xmm5, %xmm5		/* b1 */
	/* b2 */
	vaddsd	%xmm2, %xmm2, %xmm8		/* 2 s2 */
	vsubsd	%xmm8, %xmm1, %xmm9
	vaddsd	%xmm3, %xmm9, %xmm9
	vmulsd	%xmm9, %xmm9, %xmm9
	vmulsd	C1312(%rip), %xmm9, %xmm6
	vsubsd	%xmm3, %xmm1, %xmm10
	vmulsd	%xmm10, %xmm10, %xmm10
	vmulsd	C025(%rip), %xmm10, %xmm10
	vaddsd	%xmm10, %xmm6, %xmm6		/* b2 */
	/* b3 */
	vaddsd	%xmm3, %xmm3, %xmm8		/* 2 s3 */
	vsubsd	%xmm8, %xmm2, %xmm9
	vaddsd	%xmm4, %xmm9, %xmm9
	vmulsd	%xmm9, %xmm9, %xmm9
	vmulsd	C1312(%rip), %xmm9, %xmm7
	vmulsd	C3(%rip), %xmm2, %xmm10		/* 3 s2 */
	vaddsd	%xmm8, %xmm8, %xmm11		/* 4 s3 */
	vsubsd	%xmm11, %xmm10, %xmm10
	vaddsd	%xmm4, %xmm10, %xmm10
	vmulsd	%xmm10, %xmm10, %xmm10
	vmulsd	C025(%rip), %xmm10, %xmm10
	vaddsd	%xmm10, %xmm7, %xmm7		/* b3 */
	/* tau and c1,c2,c3 */
	vsubsd	%xmm7, %xmm5, %xmm8
	vandpd	CABS(%rip), %xmm8, %xmm8	/* tau */
	vmovsd	CONE(%rip), %xmm13
	vaddsd	CE36(%rip), %xmm5, %xmm9
	vdivsd	%xmm9, %xmm8, %xmm9
	vaddsd	%xmm13, %xmm9, %xmm5		/* c1 */
	vaddsd	CE36(%rip), %xmm6, %xmm9
	vdivsd	%xmm9, %xmm8, %xmm9
	vaddsd	%xmm13, %xmm9, %xmm6		/* c2 */
	vaddsd	CE36(%rip), %xmm7, %xmm9
	vdivsd	%xmm9, %xmm8, %xmm9
	vaddsd	%xmm13, %xmm9, %xmm7		/* c3 */
	/* right-face polynomials */
	vaddsd	%xmm0, %xmm0, %xmm8
	vmulsd	C7(%rip), %xmm1, %xmm9
	vsubsd	%xmm9, %xmm8, %xmm8
	vmulsd	C11(%rip), %xmm2, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vdivsd	C6(%rip), %xmm8, %xmm8		/* p1 */
	vmulsd	C5(%rip), %xmm2, %xmm9
	vsubsd	%xmm1, %xmm9, %xmm9
	vaddsd	%xmm3, %xmm3, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vdivsd	C6(%rip), %xmm9, %xmm9		/* p2 */
	vaddsd	%xmm2, %xmm2, %xmm10
	vmulsd	C5(%rip), %xmm3, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	vsubsd	%xmm4, %xmm10, %xmm10
	vdivsd	C6(%rip), %xmm10, %xmm10	/* p3 */
	vmulsd	C01(%rip), %xmm5, %xmm11
	vmulsd	C06(%rip), %xmm6, %xmm12
	vmulsd	C03(%rip), %xmm7, %xmm13
	vmovsd	%xmm8, 432(%rsp)
	vaddsd	%xmm12, %xmm11, %xmm8
	vaddsd	%xmm13, %xmm8, %xmm8		/* sum */
	vdivsd	%xmm8, %xmm11, %xmm11
	vdivsd	%xmm8, %xmm12, %xmm12
	vdivsd	%xmm8, %xmm13, %xmm13
	vmulsd	432(%rsp), %xmm11, %xmm11
	vmulsd	%xmm9, %xmm12, %xmm12
	vaddsd	%xmm12, %xmm11, %xmm11
	vmulsd	%xmm10, %xmm13, %xmm13
	vaddsd	%xmm13, %xmm11, %xmm11
	vmovsd	%xmm11, 440(%rsp)		/* raw right value */
	/* left-face polynomials */
	vmulsd	C5(%rip), %xmm1, %xmm8
	vsubsd	%xmm0, %xmm8, %xmm8
	vaddsd	%xmm2, %xmm2, %xmm11
	vaddsd	%xmm11, %xmm8, %xmm8
	vdivsd	C6(%rip), %xmm8, %xmm8		/* q1 */
	vaddsd	%xmm1, %xmm1, %xmm9
	vmulsd	C5(%rip), %xmm2, %xmm11
	vaddsd	%xmm11, %xmm9, %xmm9
	vsubsd	%xmm3, %xmm9, %xmm9
	vdivsd	C6(%rip), %xmm9, %xmm9		/* q2 */
	vmulsd	C11(%rip), %xmm2, %xmm10
	vmulsd	C7(%rip), %xmm3, %xmm11
	vsubsd	%xmm11, %xmm10, %xmm10
	vaddsd	%xmm4, %xmm4, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	vdivsd	C6(%rip), %xmm10, %xmm10	/* q3 */
	vmulsd	C03(%rip), %xmm5, %xmm11
	vmulsd	C06(%rip), %xmm6, %xmm12
	vmulsd	C01(%rip), %xmm7, %xmm13
	vmovsd	%xmm8, 432(%rsp)
	vaddsd	%xmm12, %xmm11, %xmm8
	vaddsd	%xmm13, %xmm8, %xmm8
	vdivsd	%xmm8, %xmm11, %xmm11
	vdivsd	%xmm8, %xmm12, %xmm12
	vdivsd	%xmm8, %xmm13, %xmm13
	vmulsd	432(%rsp), %xmm11, %xmm11
	vmulsd	%xmm9, %xmm12, %xmm12
	vaddsd	%xmm12, %xmm11, %xmm11
	vmulsd	%xmm10, %xmm13, %xmm13
	vaddsd	%xmm13, %xmm11, %xmm11		/* raw left value */
	/* flattening blend */
	vmovsd	440(%rsp), %xmm8
	vmulsd	%xmm15, %xmm8, %xmm8
	vmulsd	%xmm14, %xmm2, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8		/* right */
	vmulsd	%xmm15, %xmm11, %xmm10
	vaddsd	%xmm9, %xmm10, %xmm10		/* left */
	/* monotonicity test */
	vsubsd	%xmm2, %xmm8, %xmm11
	vsubsd	%xmm10, %xmm2, %xmm12
	vmulsd	%xmm12, %xmm11, %xmm11
	vxorpd	%xmm12, %xmm12, %xmm12
	vcomisd	%xmm12, %xmm11
	ja	.Lmonok
	vmovapd	%xmm2, %xmm8
	vmovapd	%xmm2, %xmm10
.Lmonok:
	vmovsd	%xmm8, 128(%rsp,%r14)		/* curR[v] */
	vmovsd	%xmm10, 64(%rsp,%r14)		/* curL[v] */
	addq	$8, %r14
	cmpq	$56, %r14
	jne	.Lvarloop

	/* floors on density and pressure */
	vmovsd	360(%rsp), %xmm0
	vmovsd	128(%rsp), %xmm1
	vmaxsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, 128(%rsp)
	vmovsd	64(%rsp), %xmm1
	vmaxsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, 64(%rsp)
	vmovsd	368(%rsp), %xmm0
	vmovsd	160(%rsp), %xmm1
	vmaxsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, 160(%rsp)
	vmovsd	96(%rsp), %xmm1
	vmaxsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, 96(%rsp)

	testq	%rbx, %rbx
	js	.Lnoface

/* ---------------- step 3 : Riemann solver at face f = c ---------------- */
	vmovsd	(%rsp), %xmm0
	vminsd	64(%rsp), %xmm0, %xmm0
	vmovsd	32(%rsp), %xmm1
	vminsd	96(%rsp), %xmm1, %xmm1
	vminsd	%xmm1, %xmm0, %xmm0
	vcomisd	352(%rsp), %xmm0
	jb	.Lzeroflux

	SIDE	0, 192, 272, 448
	SIDE	64, 232, 312, 456

	vmovsd	8(%rsp), %xmm0			/* uL */
	vmovsd	448(%rsp), %xmm1		/* aL */
	vsubsd	%xmm1, %xmm0, %xmm2
	vaddsd	%xmm1, %xmm0, %xmm3
	vmovsd	72(%rsp), %xmm4			/* uR */
	vmovsd	456(%rsp), %xmm5		/* aR */
	vsubsd	%xmm5, %xmm4, %xmm6
	vaddsd	%xmm5, %xmm4, %xmm7
	vminsd	%xmm6, %xmm2, %xmm2		/* SL */
	vmaxsd	%xmm7, %xmm3, %xmm3		/* SR */

	cmpq	$0, 416(%rsp)
	je	.Lhllc
	movq	(%rbp,%rbx,8), %rax		/* shock of cell f-1 */
	orq	8(%rbp,%rbx,8), %rax		/* shock of cell f   */
	je	.Lhllc

/* ---- HLL branch ---- */
	vxorpd	%xmm0, %xmm0, %xmm0
	vcomisd	%xmm0, %xmm2
	ja	.LcopyL				/* SL > 0 */
	vcomisd	%xmm0, %xmm3
	jb	.LcopyR				/* SR < 0 */
	vmulsd	%xmm2, %xmm3, %xmm4		/* SR*SL */
	vsubsd	%xmm2, %xmm3, %xmm5		/* SR-SL */
	xorl	%eax, %eax
.Lhllloop:
	vmovsd	272(%rsp,%rax), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6		/* SR*FL */
	vmovsd	312(%rsp,%rax), %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7		/* SL*FR */
	vsubsd	%xmm7, %xmm6, %xmm6
	vmovsd	232(%rsp,%rax), %xmm8
	vsubsd	192(%rsp,%rax), %xmm8, %xmm8	/* UR-UL */
	vmulsd	%xmm4, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm6
	vdivsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, (%r15,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.Lhllloop
	jmp	.Lvisc

.LcopyL:
	COPY5	272
	jmp	.Lvisc
.LcopyR:
	COPY5	312
	jmp	.Lvisc

.Lzeroflux:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovupd	%ymm0, (%r15)
	vmovsd	%xmm0, 32(%r15)
	jmp	.Lvisc

/* ---- HLLC branch ---- */
.Lhllc:
	vxorpd	%xmm6, %xmm6, %xmm6
	vcomisd	%xmm6, %xmm2
	jae	.LcopyL				/* SL >= 0 */
	vcomisd	%xmm6, %xmm3
	jb	.LcopyR				/* SR < 0 */
	vmovsd	8(%rsp), %xmm9			/* uL */
	vsubsd	%xmm9, %xmm2, %xmm11
	vmulsd	(%rsp), %xmm11, %xmm11		/* mL */
	vmovsd	72(%rsp), %xmm13		/* uR */
	vsubsd	%xmm13, %xmm3, %xmm15
	vmulsd	64(%rsp), %xmm15, %xmm15	/* mR */
	vmovsd	32(%rsp), %xmm10		/* pL */
	vmulsd	%xmm13, %xmm15, %xmm0		/* mR uR */
	vmulsd	%xmm9, %xmm11, %xmm1		/* mL uL */
	vsubsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm10, %xmm0, %xmm0
	vsubsd	96(%rsp), %xmm0, %xmm0
	vsubsd	%xmm11, %xmm15, %xmm1		/* mR-mL */
	vdivsd	%xmm1, %xmm0, %xmm0		/* qs */
	vsubsd	%xmm9, %xmm0, %xmm1
	vmulsd	%xmm11, %xmm1, %xmm1
	vaddsd	%xmm10, %xmm1, %xmm1		/* ps */
	vcomisd	%xmm6, %xmm0
	jb	.Lhllc_r
	xorl	%eax, %eax			/* state base   */
	movl	$192, %ecx			/* conserved    */
	movl	$272, %edx			/* phys. flux   */
	vmovapd	%xmm2, %xmm4			/* S = SL */
	jmp	.Lhllc_go
.Lhllc_r:
	movl	$64, %eax
	movl	$232, %ecx
	movl	$312, %edx
	vmovapd	%xmm3, %xmm4			/* S = SR */
.Lhllc_go:
	vmovsd	8(%rsp,%rax), %xmm5		/* u */
	vsubsd	%xmm5, %xmm4, %xmm7		/* k = S-u */
	vsubsd	%xmm0, %xmm4, %xmm8		/* d = S-qs */
	vmovsd	(%rsp,%rax), %xmm9		/* rho */
	vmulsd	%xmm7, %xmm9, %xmm10
	vdivsd	%xmm8, %xmm10, %xmm10		/* star0 */
	vmovsd	(%rsp,%rcx), %xmm11
	vsubsd	%xmm11, %xmm10, %xmm12
	vmulsd	%xmm4, %xmm12, %xmm12
	vaddsd	(%rsp,%rdx), %xmm12, %xmm12
	vmovsd	%xmm12, (%r15)
	vmulsd	%xmm0, %xmm10, %xmm12		/* star1 */
	vsubsd	8(%rsp,%rcx), %xmm12, %xmm12
	vmulsd	%xmm4, %xmm12, %xmm12
	vaddsd	8(%rsp,%rdx), %xmm12, %xmm12
	vmovsd	%xmm12, 8(%r15)
	vmovsd	16(%rsp,%rcx), %xmm11		/* rho v */
	vmulsd	%xmm7, %xmm11, %xmm12
	vdivsd	%xmm8, %xmm12, %xmm12
	vsubsd	%xmm11, %xmm12, %xmm12
	vmulsd	%xmm4, %xmm12, %xmm12
	vaddsd	16(%rsp,%rdx), %xmm12, %xmm12
	vmovsd	%xmm12, 16(%r15)
	vmovsd	24(%rsp,%rcx), %xmm11		/* rho w */
	vmulsd	%xmm7, %xmm11, %xmm12
	vdivsd	%xmm8, %xmm12, %xmm12
	vsubsd	%xmm11, %xmm12, %xmm12
	vmulsd	%xmm4, %xmm12, %xmm12
	vaddsd	24(%rsp,%rdx), %xmm12, %xmm12
	vmovsd	%xmm12, 24(%r15)
	vmovsd	32(%rsp,%rcx), %xmm11		/* E */
	vmulsd	%xmm7, %xmm11, %xmm12		/* E k */
	vmulsd	%xmm0, %xmm1, %xmm13		/* ps qs */
	vaddsd	%xmm13, %xmm12, %xmm12
	vmovsd	32(%rsp,%rax), %xmm13		/* p */
	vmulsd	%xmm5, %xmm13, %xmm13		/* p u */
	vsubsd	%xmm13, %xmm12, %xmm12
	vdivsd	%xmm8, %xmm12, %xmm12		/* star4 */
	vsubsd	%xmm11, %xmm12, %xmm12
	vmulsd	%xmm4, %xmm12, %xmm12
	vaddsd	32(%rsp,%rdx), %xmm12, %xmm12
	vmovsd	%xmm12, 32(%r15)

/* ---------------- step 4 : artificial viscosity ---------------- */
.Lvisc:
	movq	376(%rsp), %rax
	testq	%rax, %rax
	je	.Lfaceend
	vmovsd	376(%rsp), %xmm0		/* cvisc */
	vmovsd	-48(%r13), %xmm1		/* u of cell f-1 */
	vsubsd	8(%r13), %xmm1, %xmm1		/* - u of cell f */
	vxorpd	%xmm2, %xmm2, %xmm2
	vmaxsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1		/* nu */
	CONSV	-56, 480
	CONSV	0, 520
	xorl	%eax, %eax
.Lviscloop:
	vmovsd	480(%rsp,%rax), %xmm3
	vsubsd	520(%rsp,%rax), %xmm3, %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vaddsd	(%r15,%rax), %xmm3, %xmm3
	vmovsd	%xmm3, (%r15,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.Lviscloop
.Lfaceend:
	addq	$40, %r15

.Lnoface:
	/* curR -> prevR (7 doubles, padded to 8) */
	vmovupd	128(%rsp), %ymm0
	vmovupd	160(%rsp), %ymm1
	vmovupd	%ymm0, (%rsp)
	vmovupd	%ymm1, 32(%rsp)

	addq	$56, %r13
	incq	%rbx
	cmpq	%r12, %rbx
	jle	.Lcellloop

	vzeroupper
	addq	$584, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	ni_faceflux, .-ni_faceflux

	.section	.rodata
	.align	16
CABS:	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
CONE:	.double	1.0
CHALF:	.double	0.5
C025:	.double	0.25
C3:	.double	3.0
C5:	.double	5.0
C6:	.double	6.0
C7:	.double	7.0
C11:	.double	11.0
C1312:	.double	1.08333333333333333333333333333333333
C01:	.double	0.1
C03:	.double	0.3
C06:	.double	0.6
C010:	.double	0.10
C050:	.double	0.50
C075:	.double	0.75
C085:	.double	0.85
CE36:	.double	1e-36
CE99:	.double	1e-99
	.section	.note.GNU-stack,"",@progbits
