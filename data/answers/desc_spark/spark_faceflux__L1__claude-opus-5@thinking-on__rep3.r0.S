/* spark_faceflux: WENO5-Z reconstruction + HLL/HLLC Riemann solver + artificial viscosity
 * x86-64 System V, GNU as, AT&T syntax.  SSE2/AVX only (no AVX-512, no FMA).
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres, double cvisc,
 *                     double *flux)
 *   rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
 *   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 */

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

/* ---- stack frame offsets (relative to %rsp) ---- */
	.equ	LEFT,    0		/* left[7]            */
	.equ	RIGHT,   56		/* right[7]           */
	.equ	PREV,    112		/* right of prev cell */
	.equ	FLX,     168		/* F_L[5]             */
	.equ	FRX,     208		/* F_R[5]             */
	.equ	ULX,     248		/* U_L[5]             */
	.equ	URX,     288		/* U_R[5]             */
	.equ	FOUT,    328		/* F[5]               */
	.equ	RTMP,    368
	.equ	FLATV,   376
	.equ	TINYV,   384
	.equ	SMALLD,  392
	.equ	SMALLP,  400
	.equ	CVISCV,  408
	.equ	HYBRIDV, 416
	.equ	SLV,     424
	.equ	SRV,     432
	.equ	ELV,     440
	.equ	ERV,     448
	.equ	FRAME,   504

spark_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$FRAME, %rsp

	vmovsd	%xmm0, TINYV(%rsp)
	vmovsd	%xmm1, SMALLD(%rsp)
	vmovsd	%xmm2, SMALLP(%rsp)
	vmovsd	%xmm3, CVISCV(%rsp)
	movq	%rcx, HYBRIDV(%rsp)
	movq	%rdi, %r14			/* n            */
	movq	%rdx, %r15			/* shock        */
	movq	%r8,  %r12			/* flux         */
	leaq	168(%rsi), %rbx			/* &q[cell -1]  */
	movq	$-1, %r13			/* c = -1       */

/* =========================== cell loop c = -1 .. n ========================= */
.Lcell:
/* ------------------------ step 1: flattening coefficient ------------------- */
	vmovsd	.Lone(%rip), %xmm15		/* m = 1 */
	movq	$-56, %rcx			/* j offset: -56, 0, +56 */
.Lflat:
	leaq	(%rbx,%rcx), %rax		/* cell j */
	vmovsd	88(%rax), %xmm0			/* p[j+1] */
	vsubsd	-24(%rax), %xmm0, %xmm0		/* - p[j-1] */
	vandpd	.Labs(%rip), %xmm0, %xmm0	/* d1 */
	vmovsd	144(%rax), %xmm1		/* p[j+2] */
	vsubsd	-80(%rax), %xmm1, %xmm1		/* - p[j-2] */
	vandpd	.Labs(%rip), %xmm1, %xmm1	/* d2 */
	vmaxsd	.Ltiny99(%rip), %xmm1, %xmm1	/* max(d2,1e-99) */
	vdivsd	%xmm1, %xmm0, %xmm2		/* beta */
	vmovsd	40(%rax), %xmm3			/* gamma[j] */
	vmulsd	32(%rax), %xmm3, %xmm3		/* * p[j] */
	vdivsd	%xmm3, %xmm0, %xmm3		/* z */
	vmovsd	.Lc85(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4		/* 0.85 - beta */
	vdivsd	.Ld1085(%rip), %xmm4, %xmm4	/* / (0.85-0.75) */
	vminsd	.Lone(%rip), %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4		/* g */
	vmovsd	64(%rax), %xmm6			/* u[j+1] */
	vmovsd	-48(%rax), %xmm7		/* u[j-1] */
	vcomisd	%xmm7, %xmm6
	jb	.Lflatdec
	vmovsd	.Lone(%rip), %xmm4		/* g = 1 */
	jmp	.Lflatend
.Lflatdec:
	vmovsd	.Lc75(%rip), %xmm8
	vsubsd	%xmm3, %xmm8, %xmm8		/* 0.75 - z */
	vdivsd	.Lhalf(%rip), %xmm8, %xmm8	/* / (0.75-0.25) */
	vminsd	.Lone(%rip), %xmm8, %xmm8
	vmaxsd	%xmm8, %xmm4, %xmm4		/* g = max(g, ...) */
.Lflatend:
	vminsd	%xmm4, %xmm15, %xmm15		/* m = min(m,g) */
	addq	$56, %rcx
	cmpq	$112, %rcx
	jl	.Lflat
	vmovsd	%xmm15, FLATV(%rsp)

/* ---------------------------- step 2: face states -------------------------- */
	vmovsd	FLATV(%rsp), %xmm14		/* flat     */
	vmovsd	.Lone(%rip), %xmm15
	vsubsd	%xmm14, %xmm15, %xmm15		/* 1 - flat */
	xorq	%rcx, %rcx			/* k*8 */
.Lrec:
	leaq	(%rbx,%rcx), %rax
	vmovsd	-112(%rax), %xmm0		/* s0 */
	vmovsd	-56(%rax), %xmm1		/* s1 */
	vmovsd	(%rax), %xmm2			/* s2 */
	vmovsd	56(%rax), %xmm3			/* s3 */
	vmovsd	112(%rax), %xmm4		/* s4 */

	/* b1 */
	vaddsd	%xmm1, %xmm1, %xmm5
	vsubsd	%xmm5, %xmm0, %xmm6
	vaddsd	%xmm2, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.Lc1312(%rip), %xmm6, %xmm6
	vmulsd	.Lfour(%rip), %xmm1, %xmm5
	vsubsd	%xmm5, %xmm0, %xmm5
	vmulsd	.Lthree(%rip), %xmm2, %xmm8
	vaddsd	%xmm8, %xmm5, %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.Lquarter(%rip), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm6, %xmm6		/* b1 */
	/* b2 */
	vaddsd	%xmm2, %xmm2, %xmm5
	vsubsd	%xmm5, %xmm1, %xmm7
	vaddsd	%xmm3, %xmm7, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	.Lc1312(%rip), %xmm7, %xmm7
	vsubsd	%xmm3, %xmm1, %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.Lquarter(%rip), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm7, %xmm7		/* b2 */
	/* b3 */
	vaddsd	%xmm3, %xmm3, %xmm5
	vsubsd	%xmm5, %xmm2, %xmm8
	vaddsd	%xmm4, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.Lc1312(%rip), %xmm8, %xmm8
	vmulsd	.Lthree(%rip), %xmm2, %xmm5
	vmulsd	.Lfour(%rip), %xmm3, %xmm9
	vsubsd	%xmm9, %xmm5, %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vmulsd	%xmm5, %xmm5, %xmm5
	vmulsd	.Lquarter(%rip), %xmm5, %xmm5
	vaddsd	%xmm5, %xmm8, %xmm8		/* b3 */
	/* tau, c1..c3 */
	vsubsd	%xmm8, %xmm6, %xmm9
	vandpd	.Labs(%rip), %xmm9, %xmm9	/* tau */
	vmovsd	.Le36(%rip), %xmm10
	vaddsd	%xmm10, %xmm6, %xmm11
	vdivsd	%xmm11, %xmm9, %xmm11
	vaddsd	.Lone(%rip), %xmm11, %xmm11	/* c1 */
	vaddsd	%xmm10, %xmm7, %xmm12
	vdivsd	%xmm12, %xmm9, %xmm12
	vaddsd	.Lone(%rip), %xmm12, %xmm12	/* c2 */
	vaddsd	%xmm10, %xmm8, %xmm13
	vdivsd	%xmm13, %xmm9, %xmm13
	vaddsd	.Lone(%rip), %xmm13, %xmm13	/* c3 */

	/* ---- right state ---- */
	vmulsd	.Lp1(%rip), %xmm11, %xmm5
	vmulsd	.Lp6(%rip), %xmm12, %xmm6
	vmulsd	.Lp3(%rip), %xmm13, %xmm7
	vaddsd	%xmm6, %xmm5, %xmm8
	vaddsd	%xmm7, %xmm8, %xmm8
	vdivsd	%xmm8, %xmm5, %xmm5		/* w1 */
	vdivsd	%xmm8, %xmm6, %xmm6		/* w2 */
	vdivsd	%xmm8, %xmm7, %xmm7		/* w3 */
	vmulsd	.Ltwo(%rip), %xmm0, %xmm8
	vmulsd	.Lseven(%rip), %xmm1, %xmm9
	vsubsd	%xmm9, %xmm8, %xmm8
	vmulsd	.Leleven(%rip), %xmm2, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm5, %xmm8, %xmm8
	vdivsd	.Lsix(%rip), %xmm8, %xmm8
	vmulsd	.Lfive(%rip), %xmm2, %xmm9
	vsubsd	%xmm1, %xmm9, %xmm9
	vmulsd	.Ltwo(%rip), %xmm3, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vmulsd	%xmm6, %xmm9, %xmm9
	vdivsd	.Lsix(%rip), %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	.Ltwo(%rip), %xmm2, %xmm9
	vmulsd	.Lfive(%rip), %xmm3, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vsubsd	%xmm4, %xmm9, %xmm9
	vmulsd	%xmm7, %xmm9, %xmm9
	vdivsd	.Lsix(%rip), %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8		/* r */
	vmulsd	%xmm14, %xmm8, %xmm8
	vmulsd	%xmm15, %xmm2, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmovsd	%xmm8, RTMP(%rsp)

	/* ---- left state ---- */
	vmulsd	.Lp3(%rip), %xmm11, %xmm5
	vmulsd	.Lp6(%rip), %xmm12, %xmm6
	vmulsd	.Lp1(%rip), %xmm13, %xmm7
	vaddsd	%xmm6, %xmm5, %xmm8
	vaddsd	%xmm7, %xmm8, %xmm8
	vdivsd	%xmm8, %xmm5, %xmm5
	vdivsd	%xmm8, %xmm6, %xmm6
	vdivsd	%xmm8, %xmm7, %xmm7
	vmulsd	.Lfive(%rip), %xmm1, %xmm8
	vsubsd	%xmm0, %xmm8, %xmm8
	vmulsd	.Ltwo(%rip), %xmm2, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm5, %xmm8, %xmm8
	vdivsd	.Lsix(%rip), %xmm8, %xmm8
	vmulsd	.Ltwo(%rip), %xmm1, %xmm9
	vmulsd	.Lfive(%rip), %xmm2, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vsubsd	%xmm3, %xmm9, %xmm9
	vmulsd	%xmm6, %xmm9, %xmm9
	vdivsd	.Lsix(%rip), %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	.Leleven(%rip), %xmm2, %xmm9
	vmulsd	.Lseven(%rip), %xmm3, %xmm10
	vsubsd	%xmm10, %xmm9, %xmm9
	vmulsd	.Ltwo(%rip), %xmm4, %xmm10
	vaddsd	%xmm10, %xmm9, %xmm9
	vmulsd	%xmm7, %xmm9, %xmm9
	vdivsd	.Lsix(%rip), %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8		/* l */
	vmulsd	%xmm14, %xmm8, %xmm8
	vmulsd	%xmm15, %xmm2, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8		/* l (xmm8) */

	/* monotonicity check */
	vmovsd	RTMP(%rsp), %xmm9		/* r */
	vsubsd	%xmm2, %xmm9, %xmm5		/* r - s2 */
	vsubsd	%xmm8, %xmm2, %xmm6		/* s2 - l */
	vmulsd	%xmm6, %xmm5, %xmm5
	vxorpd	%xmm7, %xmm7, %xmm7
	vcomisd	%xmm7, %xmm5
	ja	.Lkeep
	vmovapd	%xmm2, %xmm9
	vmovapd	%xmm2, %xmm8
.Lkeep:
	vmovsd	%xmm9, RIGHT(%rsp,%rcx)
	vmovsd	%xmm8, LEFT(%rsp,%rcx)
	addq	$8, %rcx
	cmpq	$56, %rcx
	jne	.Lrec

	/* floors on density / pressure */
	vmovsd	SMALLD(%rsp), %xmm0
	vmovsd	SMALLP(%rsp), %xmm1
	vmovsd	LEFT+0(%rsp), %xmm2
	vmaxsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, LEFT+0(%rsp)
	vmovsd	LEFT+32(%rsp), %xmm2
	vmaxsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, LEFT+32(%rsp)
	vmovsd	RIGHT+0(%rsp), %xmm2
	vmaxsd	%xmm0, %xmm2, %xmm2
	vmovsd	%xmm2, RIGHT+0(%rsp)
	vmovsd	RIGHT+32(%rsp), %xmm2
	vmaxsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, RIGHT+32(%rsp)

	cmpq	$0, %r13
	jl	.Lskipflux

/* ------------------------- step 3: Riemann flux --------------------------- */
	vmovsd	PREV+0(%rsp), %xmm0		/* rho_L */
	vmovsd	PREV+8(%rsp), %xmm1		/* u_L   */
	vmovsd	PREV+32(%rsp), %xmm4		/* p_L   */
	vmovsd	LEFT+0(%rsp), %xmm8		/* rho_R */
	vmovsd	LEFT+32(%rsp), %xmm12		/* p_R   */
	vxorpd	%xmm15, %xmm15, %xmm15
	vcomisd	%xmm15, %xmm0
	jbe	1f
	vcomisd	TINYV(%rsp), %xmm0
	jb	.Lzero
1:	vcomisd	%xmm15, %xmm8
	jbe	2f
	vcomisd	TINYV(%rsp), %xmm8
	jb	.Lzero
2:	vcomisd	%xmm15, %xmm4
	jbe	3f
	vcomisd	TINYV(%rsp), %xmm4
	jb	.Lzero
3:	vcomisd	%xmm15, %xmm12
	jbe	4f
	vcomisd	TINYV(%rsp), %xmm12
	jb	.Lzero
4:
	/* sound speeds and wave speeds */
	vmovsd	PREV+40(%rsp), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5
	vdivsd	%xmm0, %xmm5, %xmm5
	vsqrtsd	%xmm5, %xmm5, %xmm5		/* c_L */
	vmovsd	LEFT+40(%rsp), %xmm13
	vmulsd	%xmm12, %xmm13, %xmm13
	vdivsd	%xmm8, %xmm13, %xmm13
	vsqrtsd	%xmm13, %xmm13, %xmm13		/* c_R */
	vmovsd	LEFT+8(%rsp), %xmm9		/* u_R */
	vsubsd	%xmm5, %xmm1, %xmm6
	vsubsd	%xmm13, %xmm9, %xmm7
	vminsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, SLV(%rsp)		/* SL */
	vaddsd	%xmm5, %xmm1, %xmm6
	vaddsd	%xmm13, %xmm9, %xmm7
	vmaxsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, SRV(%rsp)		/* SR */

	/* left conservative state and flux */
	vmovsd	PREV+16(%rsp), %xmm2		/* v_L */
	vmovsd	PREV+24(%rsp), %xmm3		/* w_L */
	vmulsd	%xmm1, %xmm1, %xmm6
	vmulsd	%xmm2, %xmm2, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm3, %xmm3, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	.Lhalf(%rip), %xmm0, %xmm7
	vmulsd	%xmm6, %xmm7, %xmm7
	vaddsd	PREV+48(%rsp), %xmm7, %xmm7	/* E_L */
	vmovsd	%xmm7, ELV(%rsp)
	vmovsd	%xmm0, ULX+0(%rsp)
	vmulsd	%xmm1, %xmm0, %xmm6		/* rho_L*u_L */
	vmovsd	%xmm6, ULX+8(%rsp)
	vmulsd	%xmm2, %xmm0, %xmm10
	vmovsd	%xmm10, ULX+16(%rsp)
	vmulsd	%xmm3, %xmm0, %xmm10
	vmovsd	%xmm10, ULX+24(%rsp)
	vmovsd	%xmm7, ULX+32(%rsp)
	vmovsd	%xmm6, FLX+0(%rsp)
	vmulsd	%xmm1, %xmm6, %xmm10
	vaddsd	%xmm4, %xmm10, %xmm10
	vmovsd	%xmm10, FLX+8(%rsp)
	vmulsd	%xmm2, %xmm6, %xmm10
	vmovsd	%xmm10, FLX+16(%rsp)
	vmulsd	%xmm3, %xmm6, %xmm10
	vmovsd	%xmm10, FLX+24(%rsp)
	vaddsd	%xmm4, %xmm7, %xmm10
	vmulsd	%xmm1, %xmm10, %xmm10
	vmovsd	%xmm10, FLX+32(%rsp)

	/* right conservative state and flux */
	vmovsd	LEFT+16(%rsp), %xmm10		/* v_R */
	vmovsd	LEFT+24(%rsp), %xmm11		/* w_R */
	vmulsd	%xmm9, %xmm9, %xmm6
	vmulsd	%xmm10, %xmm10, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm11, %xmm11, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	.Lhalf(%rip), %xmm8, %xmm7
	vmulsd	%xmm6, %xmm7, %xmm7
	vaddsd	LEFT+48(%rsp), %xmm7, %xmm7	/* E_R */
	vmovsd	%xmm7, ERV(%rsp)
	vmovsd	%xmm8, URX+0(%rsp)
	vmulsd	%xmm9, %xmm8, %xmm6		/* rho_R*u_R */
	vmovsd	%xmm6, URX+8(%rsp)
	vmulsd	%xmm10, %xmm8, %xmm14
	vmovsd	%xmm14, URX+16(%rsp)
	vmulsd	%xmm11, %xmm8, %xmm14
	vmovsd	%xmm14, URX+24(%rsp)
	vmovsd	%xmm7, URX+32(%rsp)
	vmovsd	%xmm6, FRX+0(%rsp)
	vmulsd	%xmm9, %xmm6, %xmm14
	vaddsd	%xmm12, %xmm14, %xmm14
	vmovsd	%xmm14, FRX+8(%rsp)
	vmulsd	%xmm10, %xmm6, %xmm14
	vmovsd	%xmm14, FRX+16(%rsp)
	vmulsd	%xmm11, %xmm6, %xmm14
	vmovsd	%xmm14, FRX+24(%rsp)
	vaddsd	%xmm12, %xmm7, %xmm14
	vmulsd	%xmm9, %xmm14, %xmm14
	vmovsd	%xmm14, FRX+32(%rsp)

	/* dispatch */
	cmpq	$0, HYBRIDV(%rsp)
	je	.Lnohyb
	movq	(%r15,%r13,8), %rax		/* shock of cell f-1 */
	testq	%rax, %rax
	jne	.Lhllpath
	movq	8(%r15,%r13,8), %rax		/* shock of cell f   */
	testq	%rax, %rax
	jne	.Lhllpath
.Lnohyb:
	vxorpd	%xmm15, %xmm15, %xmm15
	vmovsd	SLV(%rsp), %xmm6
	vcomisd	%xmm15, %xmm6
	jae	.LcpFL				/* SL >= 0 */

	/* ---- HLLC ---- */
	vmovsd	SRV(%rsp), %xmm7
	vmovsd	PREV+0(%rsp), %xmm0
	vmovsd	PREV+8(%rsp), %xmm1
	vmovsd	PREV+32(%rsp), %xmm4
	vmovsd	LEFT+0(%rsp), %xmm8
	vmovsd	LEFT+8(%rsp), %xmm9
	vmovsd	LEFT+32(%rsp), %xmm12
	vsubsd	%xmm9, %xmm7, %xmm2		/* SR - u_R */
	vsubsd	%xmm1, %xmm6, %xmm3		/* SL - u_L */
	vmulsd	%xmm9, %xmm8, %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmulsd	%xmm1, %xmm0, %xmm10
	vmulsd	%xmm3, %xmm10, %xmm10
	vsubsd	%xmm10, %xmm5, %xmm5
	vaddsd	%xmm4, %xmm5, %xmm5
	vsubsd	%xmm12, %xmm5, %xmm5		/* numerator */
	vmulsd	%xmm2, %xmm8, %xmm10
	vmulsd	%xmm3, %xmm0, %xmm11		/* rho_L*(SL-u_L) */
	vsubsd	%xmm11, %xmm10, %xmm10
	vdivsd	%xmm10, %xmm5, %xmm10		/* qs */
	vsubsd	%xmm1, %xmm10, %xmm14
	vmulsd	%xmm14, %xmm11, %xmm14
	vaddsd	%xmm4, %xmm14, %xmm14		/* ps */
	vxorpd	%xmm15, %xmm15, %xmm15
	vcomisd	%xmm15, %xmm10
	jae	.LuseL
	vcomisd	%xmm15, %xmm7
	jae	.LuseR
	jmp	.LcpFR
.LuseL:
	leaq	PREV(%rsp), %r10
	leaq	ULX(%rsp), %r11
	leaq	FLX(%rsp), %rdi
	vmovsd	ELV(%rsp), %xmm5
	vmovapd	%xmm6, %xmm7			/* S = SL */
	jmp	.Lstar
.LuseR:
	leaq	LEFT(%rsp), %r10
	leaq	URX(%rsp), %r11
	leaq	FRX(%rsp), %rdi
	vmovsd	ERV(%rsp), %xmm5		/* S = SR already in xmm7 */
.Lstar:
	vmovsd	0(%r10), %xmm0			/* rho_K */
	vmovsd	8(%r10), %xmm1			/* u_K   */
	vmovsd	16(%r10), %xmm2			/* v_K   */
	vmovsd	24(%r10), %xmm3			/* w_K   */
	vmovsd	32(%r10), %xmm4			/* p_K   */
	vsubsd	%xmm10, %xmm7, %xmm13		/* d = S - qs */
	vsubsd	%xmm1, %xmm7, %xmm6		/* S - u_K    */
	vmulsd	%xmm6, %xmm0, %xmm8
	vdivsd	%xmm13, %xmm8, %xmm8		/* Us0 */
	vmulsd	%xmm10, %xmm8, %xmm9		/* Us1 */
	vmulsd	%xmm2, %xmm0, %xmm11
	vmulsd	%xmm6, %xmm11, %xmm11
	vdivsd	%xmm13, %xmm11, %xmm11		/* Us2 */
	vmulsd	%xmm3, %xmm0, %xmm12
	vmulsd	%xmm6, %xmm12, %xmm12
	vdivsd	%xmm13, %xmm12, %xmm12		/* Us3 */
	vmulsd	%xmm6, %xmm5, %xmm5
	vdivsd	%xmm13, %xmm5, %xmm5
	vmulsd	%xmm10, %xmm14, %xmm0		/* ps*qs */
	vmulsd	%xmm1, %xmm4, %xmm1		/* p_K*u_K */
	vsubsd	%xmm1, %xmm0, %xmm0
	vdivsd	%xmm13, %xmm0, %xmm0
	vaddsd	%xmm0, %xmm5, %xmm5		/* Us4 */
	vsubsd	0(%r11), %xmm8, %xmm8
	vmulsd	%xmm7, %xmm8, %xmm8
	vaddsd	0(%rdi), %xmm8, %xmm8
	vmovsd	%xmm8, FOUT+0(%rsp)
	vsubsd	8(%r11), %xmm9, %xmm9
	vmulsd	%xmm7, %xmm9, %xmm9
	vaddsd	8(%rdi), %xmm9, %xmm9
	vmovsd	%xmm9, FOUT+8(%rsp)
	vsubsd	16(%r11), %xmm11, %xmm11
	vmulsd	%xmm7, %xmm11, %xmm11
	vaddsd	16(%rdi), %xmm11, %xmm11
	vmovsd	%xmm11, FOUT+16(%rsp)
	vsubsd	24(%r11), %xmm12, %xmm12
	vmulsd	%xmm7, %xmm12, %xmm12
	vaddsd	24(%rdi), %xmm12, %xmm12
	vmovsd	%xmm12, FOUT+24(%rsp)
	vsubsd	32(%r11), %xmm5, %xmm5
	vmulsd	%xmm7, %xmm5, %xmm5
	vaddsd	32(%rdi), %xmm5, %xmm5
	vmovsd	%xmm5, FOUT+32(%rsp)
	jmp	.Lvisc

	/* ---- HLL ---- */
.Lhllpath:
	vxorpd	%xmm15, %xmm15, %xmm15
	vmovsd	SLV(%rsp), %xmm6
	vcomisd	%xmm15, %xmm6
	ja	.LcpFL				/* SL > 0 */
	vmovsd	SRV(%rsp), %xmm7
	vcomisd	%xmm15, %xmm7
	jb	.LcpFR				/* SR < 0 */
	vsubsd	%xmm6, %xmm7, %xmm13		/* SR - SL */
	vmulsd	%xmm6, %xmm7, %xmm14		/* SR*SL   */
	xorq	%rax, %rax
.Lhllloop:
	vmovsd	FLX(%rsp,%rax), %xmm0
	vmulsd	%xmm7, %xmm0, %xmm0
	vmovsd	FRX(%rsp,%rax), %xmm1
	vmulsd	%xmm6, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	URX(%rsp,%rax), %xmm2
	vsubsd	ULX(%rsp,%rax), %xmm2, %xmm2
	vmulsd	%xmm14, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vdivsd	%xmm13, %xmm0, %xmm0
	vmovsd	%xmm0, FOUT(%rsp,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.Lhllloop
	jmp	.Lvisc

.Lzero:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, FOUT+0(%rsp)
	vmovsd	%xmm0, FOUT+8(%rsp)
	vmovsd	%xmm0, FOUT+16(%rsp)
	vmovsd	%xmm0, FOUT+24(%rsp)
	vmovsd	%xmm0, FOUT+32(%rsp)
	jmp	.Lvisc

.LcpFL:
	vmovsd	FLX+0(%rsp), %xmm0
	vmovsd	%xmm0, FOUT+0(%rsp)
	vmovsd	FLX+8(%rsp), %xmm0
	vmovsd	%xmm0, FOUT+8(%rsp)
	vmovsd	FLX+16(%rsp), %xmm0
	vmovsd	%xmm0, FOUT+16(%rsp)
	vmovsd	FLX+24(%rsp), %xmm0
	vmovsd	%xmm0, FOUT+24(%rsp)
	vmovsd	FLX+32(%rsp), %xmm0
	vmovsd	%xmm0, FOUT+32(%rsp)
	jmp	.Lvisc

.LcpFR:
	vmovsd	FRX+0(%rsp), %xmm0
	vmovsd	%xmm0, FOUT+0(%rsp)
	vmovsd	FRX+8(%rsp), %xmm0
	vmovsd	%xmm0, FOUT+8(%rsp)
	vmovsd	FRX+16(%rsp), %xmm0
	vmovsd	%xmm0, FOUT+16(%rsp)
	vmovsd	FRX+24(%rsp), %xmm0
	vmovsd	%xmm0, FOUT+24(%rsp)
	vmovsd	FRX+32(%rsp), %xmm0
	vmovsd	%xmm0, FOUT+32(%rsp)

/* ---------------------- step 4: artificial viscosity ---------------------- */
.Lvisc:
	vxorpd	%xmm15, %xmm15, %xmm15
	vmovsd	8(%rbx), %xmm1			/* u_B */
	vsubsd	-48(%rbx), %xmm1, %xmm1		/* u_B - u_A */
	vsubsd	%xmm1, %xmm15, %xmm1		/* -(u_B-u_A) */
	vmaxsd	%xmm15, %xmm1, %xmm1
	vmulsd	CVISCV(%rsp), %xmm1, %xmm1	/* nu */

	vmovsd	-56(%rbx), %xmm2		/* rho_A */
	vmovsd	(%rbx), %xmm3			/* rho_B */
	vsubsd	%xmm3, %xmm2, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	FOUT+0(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, 0(%r12)

	vmovsd	-48(%rbx), %xmm4		/* u_A */
	vmovsd	8(%rbx), %xmm5			/* u_B */
	vmulsd	%xmm4, %xmm2, %xmm0
	vmulsd	%xmm5, %xmm3, %xmm6
	vsubsd	%xmm6, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	FOUT+8(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, 8(%r12)

	vmovsd	-40(%rbx), %xmm6		/* v_A */
	vmovsd	16(%rbx), %xmm7			/* v_B */
	vmulsd	%xmm6, %xmm2, %xmm0
	vmulsd	%xmm7, %xmm3, %xmm8
	vsubsd	%xmm8, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	FOUT+16(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, 16(%r12)

	vmovsd	-32(%rbx), %xmm8		/* w_A */
	vmovsd	24(%rbx), %xmm9			/* w_B */
	vmulsd	%xmm8, %xmm2, %xmm0
	vmulsd	%xmm9, %xmm3, %xmm10
	vsubsd	%xmm10, %xmm0, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	FOUT+24(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, 24(%r12)

	vmulsd	%xmm4, %xmm4, %xmm10
	vmulsd	%xmm6, %xmm6, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	vmulsd	%xmm8, %xmm8, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	vmulsd	.Lhalf(%rip), %xmm2, %xmm11
	vmulsd	%xmm10, %xmm11, %xmm11
	vaddsd	-8(%rbx), %xmm11, %xmm11	/* C_A energy */
	vmulsd	%xmm5, %xmm5, %xmm10
	vmulsd	%xmm7, %xmm7, %xmm12
	vaddsd	%xmm12, %xmm10, %xmm10
	vmulsd	%xmm9, %xmm9, %xmm12
	vaddsd	%xmm12, %xmm10, %xmm10
	vmulsd	.Lhalf(%rip), %xmm3, %xmm12
	vmulsd	%xmm10, %xmm12, %xmm12
	vaddsd	48(%rbx), %xmm12, %xmm12	/* C_B energy */
	vsubsd	%xmm12, %xmm11, %xmm0
	vmulsd	%xmm1, %xmm0, %xmm0
	vaddsd	FOUT+32(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, 32(%r12)
	addq	$40, %r12

.Lskipflux:
	/* PREV <- RIGHT */
	vmovsd	RIGHT+0(%rsp), %xmm0
	vmovsd	%xmm0, PREV+0(%rsp)
	vmovsd	RIGHT+8(%rsp), %xmm0
	vmovsd	%xmm0, PREV+8(%rsp)
	vmovsd	RIGHT+16(%rsp), %xmm0
	vmovsd	%xmm0, PREV+16(%rsp)
	vmovsd	RIGHT+24(%rsp), %xmm0
	vmovsd	%xmm0, PREV+24(%rsp)
	vmovsd	RIGHT+32(%rsp), %xmm0
	vmovsd	%xmm0, PREV+32(%rsp)
	vmovsd	RIGHT+40(%rsp), %xmm0
	vmovsd	%xmm0, PREV+40(%rsp)
	vmovsd	RIGHT+48(%rsp), %xmm0
	vmovsd	%xmm0, PREV+48(%rsp)

	addq	$56, %rbx
	incq	%r13
	cmpq	%r14, %r13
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

/* ================================ constants =============================== */
	.section	.rodata
	.align	16
.Labs:		.quad	0x7fffffffffffffff
		.quad	0x7fffffffffffffff
	.align	8
.Lone:		.double	1.0
.Lhalf:		.double	0.5
.Lquarter:	.double	0.25
.Ltwo:		.double	2.0
.Lthree:	.double	3.0
.Lfour:		.double	4.0
.Lfive:		.double	5.0
.Lsix:		.double	6.0
.Lseven:	.double	7.0
.Leleven:	.double	11.0
.Lc85:		.double	0.85
.Lc75:		.double	0.75
.Ld1085:	.quad	0x3fb9999999999998	/* (double)0.85 - (double)0.75 */
.Lc1312:	.quad	0x3ff1555555555555	/* 13.0/12.0 */
.Ltiny99:	.double	1e-99
.Le36:		.double	1e-36
.Lp1:		.double	0.1
.Lp3:		.double	0.3
.Lp6:		.double	0.6
	.section	.note.GNU-stack,"",@progbits
