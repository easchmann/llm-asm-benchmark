/*
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux);
 *
 * x86-64 Linux, System V ABI, GNU assembler, AT&T syntax (SSE2/AVX ok)
 *
 * Register usage:
 *   r12 = n
 *   rbx = &q[cell c][0]              (advances +56 per cell)
 *   r13 = &shock[c]                  (advances +8  per cell)
 *   r14 = &flux[5*c]                 (advances +40 per cell)
 *   rbp = c (from -1 up to n)
 *   r15 = hybrid
 *   r8  = right[] block for cell c   (ping-pong)
 *   r9  = right[] block for cell c-1
 *   r10 = left[] block for cell c
 *
 * stack frame (rsp, 456 bytes):
 *   0    tiny          8   smalldens   16  smallpres   24  cvisc
 *   32   flat          40  scratch(d1)
 *   48   left[7]       104 rightA[7]    160 rightB[7]
 *   216  U_L[5]        256 F_L[5]       296 U_R[5]      336 F_R[5]
 *   376  SL            384 SR
 */

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
	.p2align 4
ni_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$456, %rsp

	movsd	%xmm0, (%rsp)			/* tiny      */
	movsd	%xmm1, 8(%rsp)			/* smalldens */
	movsd	%xmm2, 16(%rsp)			/* smallpres */
	movsd	%xmm3, 24(%rsp)			/* cvisc     */

	movq	%rdi, %r12			/* n */
	leaq	112(%rsi), %rbx			/* &q[cell -1][0]  */
	leaq	-8(%rdx), %r13			/* &shock[-1]      */
	movq	%rcx, %r15			/* hybrid          */
	leaq	-40(%r8), %r14			/* flux cursor     */
	movq	$-1, %rbp			/* c = -1          */
	leaq	104(%rsp), %r8			/* right[] (write) */
	leaq	160(%rsp), %r9			/* right[] (prev)  */

/* ==================================================================== */
/* -------------------------- cell loop ------------------------------- */
/* ==================================================================== */
.Lcell:

	/* ---------- 1) flattening coefficient ---------- */
	movsd	88(%rbx), %xmm0			/* p[c+1] */
	subsd	-24(%rbx), %xmm0		/* - p[c-1] */
	andpd	.LCabs(%rip), %xmm0		/* d1 */
	movsd	%xmm0, 40(%rsp)			/* save d1 */

	movsd	144(%rbx), %xmm1		/* p[c+2] */
	subsd	-80(%rbx), %xmm1		/* - p[c-2] */
	andpd	.LCabs(%rip), %xmm1		/* d2 */

	movsd	40(%rbx), %xmm2			/* gamma[c] */
	mulsd	32(%rbx), %xmm2			/* * p[c] */
	movsd	40(%rsp), %xmm3			/* d1 */
	divsd	%xmm2, %xmm3			/* z */

	movsd	.LC1e99(%rip), %xmm2
	maxsd	%xmm2, %xmm1			/* max(d2,1e-99) */
	movsd	40(%rsp), %xmm0			/* d1 */
	divsd	%xmm1, %xmm0			/* b */

	movsd	.LC085(%rip), %xmm1		/* 0.85 */
	subsd	%xmm0, %xmm1			/* 0.85 - b */
	divsd	.LC010(%rip), %xmm1		/* / 0.10 */
	movsd	.LC000(%rip), %xmm2
	maxsd	%xmm2, %xmm1
	movsd	.LC100(%rip), %xmm2
	minsd	%xmm2, %xmm1			/* a */

	movsd	.LC100(%rip), %xmm2		/* g = 1 */
	movsd	64(%rbx), %xmm4			/* u[c+1] */
	ucomisd	8(%rbx), %xmm4			/* u[c+1] ? u[c] */
	jae	.Lflat_keep
	movsd	.LC075(%rip), %xmm2		/* 0.75 */
	subsd	%xmm3, %xmm2			/* - z */
	divsd	.LC050(%rip), %xmm2		/* / 0.5 */
	movsd	.LC100(%rip), %xmm3
	minsd	%xmm3, %xmm2
	maxsd	%xmm1, %xmm2			/* max(a, ...) */
.Lflat_keep:
	minsd	.LC100(%rip), %xmm2		/* min(1, g) */
	movsd	%xmm2, 32(%rsp)			/* flat */

	/* ---------- 2) face states ---------- */
	xorl	%eax, %eax			/* rax = 8*k */
	leaq	48(%rsp), %r10			/* &left[0] */

.Lkloop:
	movsd	-112(%rbx,%rax,1), %xmm0	/* s0 */
	movsd	 -56(%rbx,%rax,1), %xmm1	/* s1 */
	movsd	   0(%rbx,%rax,1), %xmm2	/* s2 */
	movsd	  56(%rbx,%rax,1), %xmm3	/* s3 */
	movsd	 112(%rbx,%rax,1), %xmm4	/* s4 */

	/* R1 = (2*s0 - 7*s1 + 11*s2)/6 */
	movsd	%xmm0, %xmm8
	addsd	%xmm0, %xmm8			/* 2*s0 */
	movsd	%xmm1, %xmm5
	mulsd	.LC700(%rip), %xmm5		/* 7*s1 */
	subsd	%xmm5, %xmm8
	movsd	%xmm2, %xmm5
	mulsd	.LC1100(%rip), %xmm5		/* 11*s2 */
	addsd	%xmm5, %xmm8
	divsd	.LC600(%rip), %xmm8

	/* R2 = (-s1 + 5*s2 + 2*s3)/6 */
	movsd	%xmm2, %xmm9
	mulsd	.LC500(%rip), %xmm9		/* 5*s2 */
	subsd	%xmm1, %xmm9
	movsd	%xmm3, %xmm5
	addsd	%xmm3, %xmm5			/* 2*s3 */
	addsd	%xmm5, %xmm9
	divsd	.LC600(%rip), %xmm9

	/* R3 = (2*s2 + 5*s3 - s4)/6 */
	movsd	%xmm2, %xmm10
	addsd	%xmm2, %xmm10			/* 2*s2 */
	movsd	%xmm3, %xmm5
	mulsd	.LC500(%rip), %xmm5		/* 5*s3 */
	addsd	%xmm5, %xmm10
	subsd	%xmm4, %xmm10
	divsd	.LC600(%rip), %xmm10

	/* L1 = (-s0 + 5*s1 + 2*s2)/6 */
	movsd	%xmm1, %xmm11
	mulsd	.LC500(%rip), %xmm11		/* 5*s1 */
	subsd	%xmm0, %xmm11
	movsd	%xmm2, %xmm5
	addsd	%xmm2, %xmm5			/* 2*s2 */
	addsd	%xmm5, %xmm11
	divsd	.LC600(%rip), %xmm11

	/* L2 = (2*s1 + 5*s2 - s3)/6 */
	movsd	%xmm1, %xmm12
	addsd	%xmm1, %xmm12			/* 2*s1 */
	movsd	%xmm2, %xmm5
	mulsd	.LC500(%rip), %xmm5		/* 5*s2 */
	addsd	%xmm5, %xmm12
	subsd	%xmm3, %xmm12
	divsd	.LC600(%rip), %xmm12

	movapd	%xmm2, %xmm14			/* save s2 */

	/* L3 = (11*s2 - 7*s3 + 2*s4)/6 */
	movsd	%xmm14, %xmm13
	mulsd	.LC1100(%rip), %xmm13		/* 11*s2 */
	movsd	%xmm3, %xmm5
	mulsd	.LC700(%rip), %xmm5		/* 7*s3 */
	subsd	%xmm5, %xmm13
	movsd	%xmm4, %xmm5
	addsd	%xmm4, %xmm5			/* 2*s4 */
	addsd	%xmm5, %xmm13
	divsd	.LC600(%rip), %xmm13

	/* b1 */
	movsd	%xmm1, %xmm7
	addsd	%xmm1, %xmm7			/* 2*s1 */
	movsd	%xmm0, %xmm6
	subsd	%xmm7, %xmm6			/* s0-2*s1 */
	addsd	%xmm2, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.LC1312(%rip), %xmm6		/* 13/12 * (...)^2 */
	movsd	%xmm1, %xmm7
	mulsd	.LC400(%rip), %xmm7		/* 4*s1 */
	movsd	%xmm0, %xmm5
	subsd	%xmm7, %xmm5			/* s0-4*s1 */
	movsd	%xmm2, %xmm7
	mulsd	.LC300(%rip), %xmm7		/* 3*s2 */
	addsd	%xmm7, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	.LC025(%rip), %xmm5
	addsd	%xmm5, %xmm6
	movapd	%xmm6, %xmm5			/* b1 in xmm5 */

	/* b3 */
	movsd	%xmm3, %xmm6
	addsd	%xmm3, %xmm6			/* 2*s3 */
	movsd	%xmm2, %xmm7
	subsd	%xmm6, %xmm7			/* s2-2*s3 */
	addsd	%xmm4, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	.LC1312(%rip), %xmm7
	movsd	%xmm2, %xmm6
	mulsd	.LC300(%rip), %xmm6		/* 3*s2 */
	movsd	%xmm3, %xmm0
	mulsd	.LC400(%rip), %xmm0		/* 4*s3 */
	subsd	%xmm0, %xmm6			/* 3*s2 - 4*s3 */
	addsd	%xmm4, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.LC025(%rip), %xmm6
	addsd	%xmm6, %xmm7			/* b3 in xmm7 */

	/* b2 */
	movsd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6			/* 2*s2 */
	movsd	%xmm1, %xmm0
	subsd	%xmm6, %xmm0			/* s1-2*s2 */
	addsd	%xmm3, %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC1312(%rip), %xmm0
	movsd	%xmm1, %xmm6
	subsd	%xmm3, %xmm6			/* s1-s3 */
	mulsd	%xmm6, %xmm6
	mulsd	.LC025(%rip), %xmm6
	addsd	%xmm6, %xmm0			/* b2 in xmm0 */

	/* tau, ck */
	movsd	%xmm5, %xmm1
	subsd	%xmm7, %xmm1			/* b1 - b3 */
	andpd	.LCabs(%rip), %xmm1		/* tau */
	movsd	.LC1e36(%rip), %xmm2
	movsd	%xmm5, %xmm3
	addsd	%xmm2, %xmm3			/* b1+1e-36 */
	movsd	%xmm0, %xmm4
	addsd	%xmm2, %xmm4			/* b2+1e-36 */
	addsd	%xmm2, %xmm7			/* b3+1e-36 */
	movsd	%xmm1, %xmm5
	divsd	%xmm3, %xmm5			/* tau/(b1+..) */
	movsd	%xmm1, %xmm6
	divsd	%xmm4, %xmm6			/* tau/(b2+..) */
	divsd	%xmm7, %xmm1			/* tau/(b3+..) */
	movsd	.LC100(%rip), %xmm0
	addsd	%xmm0, %xmm5			/* ck1 */
	addsd	%xmm0, %xmm6			/* ck2 */
	addsd	%xmm0, %xmm1			/* ck3 */

	/* right weights (0.1, 0.6, 0.3) */
	movsd	%xmm5, %xmm0
	mulsd	.LC010(%rip), %xmm0
	movsd	%xmm6, %xmm2
	mulsd	.LC060(%rip), %xmm2
	movsd	%xmm1, %xmm3
	mulsd	.LC030(%rip), %xmm3
	movapd	%xmm0, %xmm4
	addsd	%xmm2, %xmm4
	addsd	%xmm3, %xmm4			/* sum */
	divsd	%xmm4, %xmm0
	divsd	%xmm4, %xmm2
	divsd	%xmm4, %xmm3
	mulsd	%xmm8, %xmm0			/* w1*R1 */
	mulsd	%xmm9, %xmm2			/* w2*R2 */
	mulsd	%xmm10, %xmm3			/* w3*R3 */
	addsd	%xmm2, %xmm0
	addsd	%xmm3, %xmm0			/* r */

	/* left weights (0.3, 0.6, 0.1) */
	movsd	%xmm5, %xmm2
	mulsd	.LC030(%rip), %xmm2
	movsd	%xmm6, %xmm3
	mulsd	.LC060(%rip), %xmm3
	movsd	%xmm1, %xmm4
	mulsd	.LC010(%rip), %xmm4
	movapd	%xmm2, %xmm5
	addsd	%xmm3, %xmm5
	addsd	%xmm4, %xmm5			/* sum */
	divsd	%xmm5, %xmm2
	divsd	%xmm5, %xmm3
	divsd	%xmm5, %xmm4
	mulsd	%xmm11, %xmm2			/* w1*L1 */
	mulsd	%xmm12, %xmm3			/* w2*L2 */
	mulsd	%xmm13, %xmm4			/* w3*L3 */
	addsd	%xmm3, %xmm2
	addsd	%xmm4, %xmm2			/* l */

	/* flattening mixing */
	movsd	32(%rsp), %xmm3			/* flat */
	movsd	.LC100(%rip), %xmm4
	movapd	%xmm4, %xmm5
	subsd	%xmm3, %xmm5			/* 1 - flat */
	mulsd	%xmm14, %xmm5			/* (1-flat)*s2 */
	mulsd	%xmm3, %xmm2			/* flat*l */
	addsd	%xmm5, %xmm2			/* l */
	mulsd	%xmm3, %xmm0			/* flat*r */
	addsd	%xmm5, %xmm0			/* r */

	/* monotonicity fallback */
	movapd	%xmm0, %xmm3
	subsd	%xmm14, %xmm3			/* r - s2 */
	movapd	%xmm14, %xmm4
	subsd	%xmm2, %xmm4			/* s2 - l */
	mulsd	%xmm4, %xmm3
	xorpd	%xmm5, %xmm5
	ucomisd	%xmm5, %xmm3
	ja	.Lmono_ok
	movapd	%xmm14, %xmm2
	movapd	%xmm14, %xmm0
.Lmono_ok:
	movsd	%xmm2, (%r10,%rax,1)		/* left[k]  */
	movsd	%xmm0, (%r8,%rax,1)		/* right[k] */
	addq	$8, %rax
	cmpq	$56, %rax
	jne	.Lkloop

	/* clamp density and pressure */
	movsd	8(%rsp), %xmm0			/* smalldens */
	movsd	(%r10), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, (%r10)
	movsd	(%r8), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, (%r8)
	movsd	16(%rsp), %xmm0			/* smallpres */
	movsd	32(%r10), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, 32(%r10)
	movsd	32(%r8), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, 32(%r8)

	/* no face before cell -1 */
	testq	%rbp, %rbp
	js	.Lnext

/* ==================================================================== */
/* ----------------------- 3) Riemann flux ---------------------------- */
/* ==================================================================== */
	movsd	0(%r9), %xmm0			/* rhoL */
	movsd	0(%r10), %xmm1			/* rhoR */
	movsd	32(%r9), %xmm2			/* pL   */
	movsd	32(%r10), %xmm3			/* pR   */
	movapd	%xmm0, %xmm4
	minsd	%xmm1, %xmm4
	minsd	%xmm2, %xmm4
	minsd	%xmm3, %xmm4
	movsd	(%rsp), %xmm5			/* tiny */
	ucomisd	%xmm5, %xmm4
	jb	.Lzero

	/* ---- U_L , F_L ---- */
	movsd	0(%r9), %xmm0			/* rhoL */
	movsd	%xmm0, 216(%rsp)
	movsd	8(%r9), %xmm1			/* uL */
	movsd	16(%r9), %xmm2			/* vL */
	movsd	24(%r9), %xmm3			/* wL */
	movsd	32(%r9), %xmm4			/* pL  */
	movsd	48(%r9), %xmm5			/* reL */
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 224(%rsp)		/* U_L[1] */
	movapd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, 232(%rsp)		/* U_L[2] */
	movapd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, 240(%rsp)		/* U_L[3] */
	movapd	%xmm1, %xmm9
	mulsd	%xmm1, %xmm9
	movapd	%xmm2, %xmm10
	mulsd	%xmm2, %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm3, %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm0, %xmm9
	mulsd	.LC050(%rip), %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, 248(%rsp)		/* U_L[4] */
	movsd	216(%rsp), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 256(%rsp)		/* F_L[0] */
	movsd	224(%rsp), %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm4, %xmm10
	movsd	%xmm10, 264(%rsp)		/* F_L[1] */
	movsd	232(%rsp), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 272(%rsp)		/* F_L[2] */
	movsd	240(%rsp), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 280(%rsp)		/* F_L[3] */
	movsd	248(%rsp), %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 288(%rsp)		/* F_L[4] */

	/* ---- U_R , F_R ---- */
	movsd	0(%r10), %xmm0			/* rhoR */
	movsd	%xmm0, 296(%rsp)
	movsd	8(%r10), %xmm1			/* uR */
	movsd	16(%r10), %xmm2			/* vR */
	movsd	24(%r10), %xmm3			/* wR */
	movsd	32(%r10), %xmm4			/* pR  */
	movsd	48(%r10), %xmm5			/* reR */
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 304(%rsp)
	movapd	%xmm0, %xmm7
	mulsd	%xmm2, %xmm7
	movsd	%xmm7, 312(%rsp)
	movapd	%xmm0, %xmm8
	mulsd	%xmm3, %xmm8
	movsd	%xmm8, 320(%rsp)
	movapd	%xmm1, %xmm9
	mulsd	%xmm1, %xmm9
	movapd	%xmm2, %xmm10
	mulsd	%xmm2, %xmm10
	addsd	%xmm10, %xmm9
	movapd	%xmm3, %xmm10
	mulsd	%xmm3, %xmm10
	addsd	%xmm10, %xmm9
	mulsd	%xmm0, %xmm9
	mulsd	.LC050(%rip), %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, 328(%rsp)
	movsd	296(%rsp), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 336(%rsp)
	movsd	304(%rsp), %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm4, %xmm10
	movsd	%xmm10, 344(%rsp)
	movsd	312(%rsp), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 352(%rsp)
	movsd	320(%rsp), %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 360(%rsp)
	movsd	328(%rsp), %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, 368(%rsp)

	/* ---- SL , SR ---- */
	movsd	40(%r9), %xmm0			/* gammaL */
	movsd	32(%r9), %xmm1
	movsd	0(%r9), %xmm2
	movsd	8(%r9), %xmm3			/* uL */
	movapd	%xmm0, %xmm4
	mulsd	%xmm1, %xmm4
	divsd	%xmm2, %xmm4
	sqrtsd	%xmm4, %xmm4			/* cL */
	movsd	40(%r10), %xmm5
	movsd	32(%r10), %xmm6
	movsd	0(%r10), %xmm7
	movsd	8(%r10), %xmm8			/* uR */
	movapd	%xmm5, %xmm9
	mulsd	%xmm6, %xmm9
	divsd	%xmm7, %xmm9
	sqrtsd	%xmm9, %xmm9			/* cR */
	movapd	%xmm3, %xmm10
	subsd	%xmm4, %xmm10
	movapd	%xmm8, %xmm11
	subsd	%xmm9, %xmm11
	minsd	%xmm11, %xmm10			/* SL */
	movsd	%xmm10, 376(%rsp)
	movapd	%xmm3, %xmm12
	addsd	%xmm4, %xmm12
	movapd	%xmm8, %xmm13
	addsd	%xmm9, %xmm13
	maxsd	%xmm13, %xmm12			/* SR */
	movsd	%xmm12, 384(%rsp)

	/* ---- solver selection ---- */
	testq	%r15, %r15
	jz	.Lstd
	cmpq	$0, (%r13)			/* shock[f-1] */
	jne	.Lhyb
	cmpq	$0, 8(%r13)			/* shock[f]   */
	je	.Lstd

.Lhyb:
	movsd	376(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.LuseFL				/* SL > 0 */
	movsd	384(%rsp), %xmm2
	ucomisd	%xmm1, %xmm2
	jb	.LuseFR				/* SR < 0 */
	/* HLL */
	movsd	376(%rsp), %xmm8		/* SL */
	movsd	384(%rsp), %xmm9		/* SR */
	movapd	%xmm9, %xmm10
	mulsd	%xmm8, %xmm10			/* SR*SL */
	movapd	%xmm9, %xmm11
	subsd	%xmm8, %xmm11			/* SR - SL */
	xorl	%eax, %eax
.Lhll:
	movsd	256(%rsp,%rax,1), %xmm0
	mulsd	%xmm9, %xmm0			/* SR*F_L */
	movsd	336(%rsp,%rax,1), %xmm1
	mulsd	%xmm8, %xmm1			/* SL*F_R */
	subsd	%xmm1, %xmm0
	movsd	296(%rsp,%rax,1), %xmm1
	subsd	216(%rsp,%rax,1), %xmm1		/* U_R - U_L */
	mulsd	%xmm10, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm11, %xmm0
	movsd	%xmm0, (%r14,%rax,1)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.Lhll
	jmp	.Lav

.Lstd:
	movsd	376(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.LuseFL				/* SL >= 0 */
	movsd	384(%rsp), %xmm2
	ucomisd	%xmm1, %xmm2
	jb	.LuseFR				/* SR < 0 */

	/* two-shock (exact-ish) */
	movsd	376(%rsp), %xmm0		/* SL */
	movsd	8(%r9), %xmm1			/* uL */
	subsd	%xmm1, %xmm0
	mulsd	0(%r9), %xmm0			/* lam */
	movsd	384(%rsp), %xmm2		/* SR */
	movsd	8(%r10), %xmm3			/* uR */
	subsd	%xmm3, %xmm2
	mulsd	0(%r10), %xmm2			/* rm  */
	movapd	%xmm2, %xmm4
	mulsd	%xmm3, %xmm4			/* rm*uR */
	movapd	%xmm0, %xmm5
	mulsd	%xmm1, %xmm5			/* lam*uL */
	subsd	%xmm5, %xmm4
	addsd	32(%r9), %xmm4			/* + pL */
	subsd	32(%r10), %xmm4		/* - pR */
	movapd	%xmm2, %xmm5
	subsd	%xmm0, %xmm5			/* rm - lam */
	divsd	%xmm5, %xmm4			/* qs */
	movapd	%xmm4, %xmm5
	subsd	%xmm1, %xmm5			/* qs - uL */
	mulsd	%xmm0, %xmm5			/* lam*(qs-uL) */
	addsd	32(%r9), %xmm5			/* ps */
	xorpd	%xmm6, %xmm6
	ucomisd	%xmm6, %xmm4
	jae	.LkL
	/* K = R */
	movsd	384(%rsp), %xmm6		/* S */
	movsd	8(%r10), %xmm7			/* uK */
	movsd	0(%r10), %xmm8			/* rhoK */
	movsd	32(%r10), %xmm9			/* pK */
	leaq	296(%rsp), %rdx			/* &U_K */
	leaq	336(%rsp), %rcx			/* &F_K */
	jmp	.Lkcom
.LkL:
	movsd	376(%rsp), %xmm6
	movsd	8(%r9), %xmm7
	movsd	0(%r9), %xmm8
	movsd	32(%r9), %xmm9
	leaq	216(%rsp), %rdx
	leaq	256(%rsp), %rcx
.Lkcom:
	movapd	%xmm6, %xmm10
	subsd	%xmm7, %xmm10			/* nk */
	movapd	%xmm6, %xmm11
	subsd	%xmm4, %xmm11			/* dk */
	movapd	%xmm8, %xmm0
	mulsd	%xmm10, %xmm0
	divsd	%xmm11, %xmm0			/* Us0 */
	movapd	%xmm0, %xmm1
	mulsd	%xmm4, %xmm1			/* Us1 */
	movsd	16(%rdx), %xmm2
	mulsd	%xmm10, %xmm2
	divsd	%xmm11, %xmm2			/* Us2 */
	movsd	24(%rdx), %xmm3
	mulsd	%xmm10, %xmm3
	divsd	%xmm11, %xmm3			/* Us3 */
	movsd	32(%rdx), %xmm12
	mulsd	%xmm10, %xmm12			/* U4*nk */
	movapd	%xmm5, %xmm13
	mulsd	%xmm4, %xmm13			/* ps*qs */
	addsd	%xmm13, %xmm12
	movapd	%xmm9, %xmm13
	mulsd	%xmm7, %xmm13			/* pK*uK */
	subsd	%xmm13, %xmm12
	divsd	%xmm11, %xmm12			/* Us4 */
	movapd	%xmm0, %xmm13
	subsd	(%rdx), %xmm13
	mulsd	%xmm6, %xmm13
	addsd	(%rcx), %xmm13
	movsd	%xmm13, 0(%r14)
	movapd	%xmm1, %xmm13
	subsd	8(%rdx), %xmm13
	mulsd	%xmm6, %xmm13
	addsd	8(%rcx), %xmm13
	movsd	%xmm13, 8(%r14)
	movapd	%xmm2, %xmm13
	subsd	16(%rdx), %xmm13
	mulsd	%xmm6, %xmm13
	addsd	16(%rcx), %xmm13
	movsd	%xmm13, 16(%r14)
	movapd	%xmm3, %xmm13
	subsd	24(%rdx), %xmm13
	mulsd	%xmm6, %xmm13
	addsd	24(%rcx), %xmm13
	movsd	%xmm13, 24(%r14)
	movapd	%xmm12, %xmm13
	subsd	32(%rdx), %xmm13
	mulsd	%xmm6, %xmm13
	addsd	32(%rcx), %xmm13
	movsd	%xmm13, 32(%r14)
	jmp	.Lav

.LuseFL:
	movsd	256(%rsp), %xmm0
	movsd	%xmm0, 0(%r14)
	movsd	264(%rsp), %xmm0
	movsd	%xmm0, 8(%r14)
	movsd	272(%rsp), %xmm0
	movsd	%xmm0, 16(%r14)
	movsd	280(%rsp), %xmm0
	movsd	%xmm0, 24(%r14)
	movsd	288(%rsp), %xmm0
	movsd	%xmm0, 32(%r14)
	jmp	.Lav

.LuseFR:
	movsd	336(%rsp), %xmm0
	movsd	%xmm0, 0(%r14)
	movsd	344(%rsp), %xmm0
	movsd	%xmm0, 8(%r14)
	movsd	352(%rsp), %xmm0
	movsd	%xmm0, 16(%r14)
	movsd	360(%rsp), %xmm0
	movsd	%xmm0, 24(%r14)
	movsd	368(%rsp), %xmm0
	movsd	%xmm0, 32(%r14)
	jmp	.Lav

.Lzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r14)
	movsd	%xmm0, 8(%r14)
	movsd	%xmm0, 16(%r14)
	movsd	%xmm0, 24(%r14)
	movsd	%xmm0, 32(%r14)

/* ==================================================================== */
/* ------------------- 4) artificial viscosity ------------------------ */
/* ==================================================================== */
.Lav:
	movsd	24(%rsp), %xmm0			/* cvisc */
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	je	.Lnext

	movsd	-48(%rbx), %xmm1		/* u_A */
	subsd	8(%rbx), %xmm1			/* u_A - u_B */
	xorpd	%xmm2, %xmm2
	maxsd	%xmm2, %xmm1			/* max(...,0) */
	mulsd	%xmm0, %xmm1			/* nu */

	movsd	-56(%rbx), %xmm2		/* d0 */
	subsd	0(%rbx), %xmm2

	movsd	-48(%rbx), %xmm3		/* d1 */
	mulsd	-56(%rbx), %xmm3
	movsd	8(%rbx), %xmm4
	mulsd	0(%rbx), %xmm4
	subsd	%xmm4, %xmm3

	movsd	-40(%rbx), %xmm4		/* d2 */
	mulsd	-56(%rbx), %xmm4
	movsd	16(%rbx), %xmm5
	mulsd	0(%rbx), %xmm5
	subsd	%xmm5, %xmm4

	movsd	-32(%rbx), %xmm5		/* d3 */
	mulsd	-56(%rbx), %xmm5
	movsd	24(%rbx), %xmm6
	mulsd	0(%rbx), %xmm6
	subsd	%xmm6, %xmm5

	movsd	-48(%rbx), %xmm6		/* C_A[4] */
	mulsd	%xmm6, %xmm6
	movsd	-40(%rbx), %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	movsd	-32(%rbx), %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	mulsd	-56(%rbx), %xmm6
	mulsd	.LC050(%rip), %xmm6
	addsd	-8(%rbx), %xmm6

	movsd	8(%rbx), %xmm7			/* C_B[4] */
	mulsd	%xmm7, %xmm7
	movsd	16(%rbx), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7
	movsd	24(%rbx), %xmm8
	mulsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm7
	mulsd	0(%rbx), %xmm7
	mulsd	.LC050(%rip), %xmm7
	addsd	48(%rbx), %xmm7
	subsd	%xmm7, %xmm6			/* d4 */

	/* flux += nu * di */
	movsd	0(%r14), %xmm7
	movapd	%xmm1, %xmm8
	mulsd	%xmm2, %xmm8
	addsd	%xmm8, %xmm7
	movsd	%xmm7, 0(%r14)

	movsd	8(%r14), %xmm7
	movapd	%xmm1, %xmm8
	mulsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm7
	movsd	%xmm7, 8(%r14)

	movsd	16(%r14), %xmm7
	movapd	%xmm1, %xmm8
	mulsd	%xmm4, %xmm8
	addsd	%xmm8, %xmm7
	movsd	%xmm7, 16(%r14)

	movsd	24(%r14), %xmm7
	movapd	%xmm1, %xmm8
	mulsd	%xmm5, %xmm8
	addsd	%xmm8, %xmm7
	movsd	%xmm7, 24(%r14)

	movsd	32(%r14), %xmm7
	movapd	%xmm1, %xmm8
	mulsd	%xmm6, %xmm8
	addsd	%xmm8, %xmm7
	movsd	%xmm7, 32(%r14)

/* ==================================================================== */
/* --------------------------- next cell ------------------------------ */
/* ==================================================================== */
.Lnext:
	xchgq	%r8, %r9
	addq	$56, %rbx
	addq	$8, %r13
	addq	$40, %r14
	incq	%rbp
	cmpq	%r12, %rbp
	jle	.Lcell

	addq	$456, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	ni_faceflux, .-ni_faceflux

	.section	.rodata
	.p2align 4
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.p2align 3
.LC000:	.double	0.0
.LC010:	.double	0.1
.LC025:	.double	0.25
.LC030:	.double	0.3
.LC050:	.double	0.5
.LC060:	.double	0.6
.LC075:	.double	0.75
.LC085:	.double	0.85
.LC100:	.double	1.0
.LC300:	.double	3.0
.LC400:	.double	4.0
.LC500:	.double	5.0
.LC600:	.double	6.0
.LC700:	.double	7.0
.LC1100:.double	11.0
.LC1312:.double	1.0833333333333333	/* 13.0/12.0 */
.LC1e36:.double	1e-36
.LC1e99:.double	1e-99

	.section	.note.GNU-stack,"",@progbits
