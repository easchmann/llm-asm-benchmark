/* ni_faceflux : WENO-Z reconstruction + HLLC/HLL Riemann solver + artificial viscosity
 *
 *   void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                    double tiny, double smalldens, double smallpres,
 *                    double cvisc, double *flux)
 *
 *   rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
 *   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 *
 * Stack frame (relative to %rsp, constant inside the function):
 *     0 .. 111   buffer A : 7 doubles right-face state, 7 doubles left-face state
 *   112 .. 223   buffer B : idem
 *   224 .. 263   FL (5 doubles)
 *   264 .. 303   FR (5 doubles)
 *   304 .. 343   UL (5 doubles)
 *   344 .. 383   UR (5 doubles)
 *   384          tiny
 *   392          smalldens
 *   400          smallpres
 *   408          cvisc
 *   416          aL
 *   424          aR
 *   448          13/12
 *   456          viscosity flag
 */

	.text
	.globl ni_faceflux
	.type  ni_faceflux, @function
ni_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$472, %rsp

	vmovsd	%xmm0, 384(%rsp)		/* tiny      */
	vmovsd	%xmm1, 392(%rsp)		/* smalldens */
	vmovsd	%xmm2, 400(%rsp)		/* smallpres */
	vmovsd	%xmm3, 408(%rsp)		/* cvisc     */

	vmovsd	.Lc13(%rip), %xmm4
	vdivsd	.Lc12(%rip), %xmm4, %xmm4
	vmovsd	%xmm4, 448(%rsp)		/* 13/12 */

	movq	$1, 456(%rsp)
	vxorpd	%xmm5, %xmm5, %xmm5
	vucomisd %xmm5, %xmm3
	jne	1f
	movq	$0, 456(%rsp)
1:
	movq	%rdx, %rbp			/* shock      */
	movq	%r8,  %r14			/* flux       */
	movq	%rsi, %rbx			/* qbase, c=-1 */
	movq	%rsp, %r12			/* cur buffer  */
	leaq	112(%rsp), %r13			/* prev buffer */
	xorq	%r15, %r15			/* i = 0       */
	leaq	2(%rdi), %rsi			/* n+2         */

/* ------------------------------------------------------------------ */
/*  main loop : iteration i handles cell c = i-1 and (for i>=1) face i-1 */
/* ------------------------------------------------------------------ */
.Lcellloop:

	/* ---------------- step 1 : flattening coefficient -------------- */
	vmovsd	200(%rbx), %xmm0		/* p[c+1] */
	vsubsd	88(%rbx), %xmm0, %xmm0		/* - p[c-1] */
	vandpd	.Labs(%rip), %xmm0, %xmm0	/* d */
	vmovsd	256(%rbx), %xmm1		/* p[c+2] */
	vsubsd	32(%rbx), %xmm1, %xmm1		/* - p[c-2] */
	vandpd	.Labs(%rip), %xmm1, %xmm1
	vmaxsd	.Ltiny99(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* b */
	vmovsd	152(%rbx), %xmm3		/* gamma[c] */
	vmulsd	144(%rbx), %xmm3, %xmm3		/* gamma*p */
	vdivsd	%xmm3, %xmm0, %xmm3		/* z */
	vmovsd	.Lone(%rip), %xmm15
	vmovsd	176(%rbx), %xmm4		/* u[c+1] */
	vcomisd	120(%rbx), %xmm4		/* vs u[c] */
	jae	.Lflatdone
	vmovsd	.Lc085(%rip), %xmm6
	vsubsd	%xmm2, %xmm6, %xmm6
	vdivsd	.Lc010(%rip), %xmm6, %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7
	vmaxsd	%xmm7, %xmm6, %xmm6
	vminsd	%xmm15, %xmm6, %xmm6		/* t1 in [0,1] */
	vmovsd	.Lc075(%rip), %xmm8
	vsubsd	%xmm3, %xmm8, %xmm8
	vdivsd	.Lc050(%rip), %xmm8, %xmm8
	vminsd	%xmm15, %xmm8, %xmm8		/* t2 <= 1 */
	vmaxsd	%xmm8, %xmm6, %xmm6
	vminsd	%xmm15, %xmm6, %xmm15		/* coefficient */
.Lflatdone:
	vmovsd	.Lone(%rip), %xmm14
	vsubsd	%xmm15, %xmm14, %xmm14		/* 1 - coefficient */

	/* ---------------- step 2 : reconstruction ---------------------- */
	xorq	%r9, %r9
.Lvarloop:
	vmovsd	   (%rbx,%r9), %xmm0		/* s0 */
	vmovsd	 56(%rbx,%r9), %xmm1		/* s1 */
	vmovsd	112(%rbx,%r9), %xmm2		/* s2 */
	vmovsd	168(%rbx,%r9), %xmm3		/* s3 */
	vmovsd	224(%rbx,%r9), %xmm4		/* s4 */

	/* b1 */
	vaddsd	%xmm1, %xmm1, %xmm12
	vsubsd	%xmm12, %xmm0, %xmm12
	vaddsd	%xmm2, %xmm12, %xmm12
	vmulsd	%xmm12, %xmm12, %xmm12
	vmulsd	448(%rsp), %xmm12, %xmm5
	vmovsd	.Lc4(%rip), %xmm13
	vmulsd	%xmm1, %xmm13, %xmm13
	vsubsd	%xmm13, %xmm0, %xmm13
	vmovsd	.Lc3(%rip), %xmm12
	vmulsd	%xmm2, %xmm12, %xmm12
	vaddsd	%xmm12, %xmm13, %xmm13
	vmulsd	%xmm13, %xmm13, %xmm13
	vmulsd	.Lquarter(%rip), %xmm13, %xmm13
	vaddsd	%xmm13, %xmm5, %xmm5

	/* b2 */
	vaddsd	%xmm2, %xmm2, %xmm12
	vsubsd	%xmm12, %xmm1, %xmm12
	vaddsd	%xmm3, %xmm12, %xmm12
	vmulsd	%xmm12, %xmm12, %xmm12
	vmulsd	448(%rsp), %xmm12, %xmm6
	vsubsd	%xmm3, %xmm1, %xmm13
	vmulsd	%xmm13, %xmm13, %xmm13
	vmulsd	.Lquarter(%rip), %xmm13, %xmm13
	vaddsd	%xmm13, %xmm6, %xmm6

	/* b3 */
	vaddsd	%xmm3, %xmm3, %xmm12
	vsubsd	%xmm12, %xmm2, %xmm12
	vaddsd	%xmm4, %xmm12, %xmm12
	vmulsd	%xmm12, %xmm12, %xmm12
	vmulsd	448(%rsp), %xmm12, %xmm7
	vmovsd	.Lc3(%rip), %xmm13
	vmulsd	%xmm2, %xmm13, %xmm13
	vmovsd	.Lc4(%rip), %xmm12
	vmulsd	%xmm3, %xmm12, %xmm12
	vsubsd	%xmm12, %xmm13, %xmm13
	vaddsd	%xmm4, %xmm13, %xmm13
	vmulsd	%xmm13, %xmm13, %xmm13
	vmulsd	.Lquarter(%rip), %xmm13, %xmm13
	vaddsd	%xmm13, %xmm7, %xmm7

	/* tau = |b1 - b3| */
	vsubsd	%xmm7, %xmm5, %xmm8
	vandpd	.Labs(%rip), %xmm8, %xmm8

	/* c_k = 1 + tau/(b_k + 1e-36) */
	vaddsd	.Leps(%rip), %xmm5, %xmm9
	vdivsd	%xmm9, %xmm8, %xmm9
	vaddsd	.Lone(%rip), %xmm9, %xmm9
	vaddsd	.Leps(%rip), %xmm6, %xmm10
	vdivsd	%xmm10, %xmm8, %xmm10
	vaddsd	.Lone(%rip), %xmm10, %xmm10
	vaddsd	.Leps(%rip), %xmm7, %xmm11
	vdivsd	%xmm11, %xmm8, %xmm11
	vaddsd	.Lone(%rip), %xmm11, %xmm11

	/* ---- right face value ---- */
	vmulsd	.Lc01(%rip), %xmm9,  %xmm5	/* w1 */
	vmulsd	.Lc06(%rip), %xmm10, %xmm6	/* w2 */
	vmulsd	.Lc03(%rip), %xmm11, %xmm7	/* w3 */
	vaddsd	%xmm6, %xmm5, %xmm8
	vaddsd	%xmm7, %xmm8, %xmm8		/* sum */
	/* p1 = (2 s0 - 7 s1 + 11 s2)/6 */
	vaddsd	%xmm0, %xmm0, %xmm12
	vmovsd	.Lc7(%rip), %xmm13
	vmulsd	%xmm1, %xmm13, %xmm13
	vsubsd	%xmm13, %xmm12, %xmm12
	vmovsd	.Lc11(%rip), %xmm13
	vmulsd	%xmm2, %xmm13, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vdivsd	.Lc6(%rip), %xmm12, %xmm12
	vmulsd	%xmm12, %xmm5, %xmm5
	/* p2 = (-s1 + 5 s2 + 2 s3)/6 */
	vmovsd	.Lc5(%rip), %xmm12
	vmulsd	%xmm2, %xmm12, %xmm12
	vsubsd	%xmm1, %xmm12, %xmm12
	vaddsd	%xmm3, %xmm3, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vdivsd	.Lc6(%rip), %xmm12, %xmm12
	vmulsd	%xmm12, %xmm6, %xmm6
	/* p3 = (2 s2 + 5 s3 - s4)/6 */
	vaddsd	%xmm2, %xmm2, %xmm12
	vmovsd	.Lc5(%rip), %xmm13
	vmulsd	%xmm3, %xmm13, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vsubsd	%xmm4, %xmm12, %xmm12
	vdivsd	.Lc6(%rip), %xmm12, %xmm12
	vmulsd	%xmm12, %xmm7, %xmm7
	vaddsd	%xmm6, %xmm5, %xmm5
	vaddsd	%xmm7, %xmm5, %xmm5
	vdivsd	%xmm8, %xmm5, %xmm5		/* right value */
	vmulsd	%xmm15, %xmm5, %xmm5
	vmulsd	%xmm14, %xmm2, %xmm12
	vaddsd	%xmm12, %xmm5, %xmm5		/* flattened */

	/* ---- left face value ---- */
	vmulsd	.Lc03(%rip), %xmm9,  %xmm6	/* w1 */
	vmulsd	.Lc06(%rip), %xmm10, %xmm7	/* w2 */
	vmulsd	.Lc01(%rip), %xmm11, %xmm8	/* w3 */
	vaddsd	%xmm7, %xmm6, %xmm9
	vaddsd	%xmm8, %xmm9, %xmm9		/* sum */
	/* q1 = (-s0 + 5 s1 + 2 s2)/6 */
	vmovsd	.Lc5(%rip), %xmm12
	vmulsd	%xmm1, %xmm12, %xmm12
	vsubsd	%xmm0, %xmm12, %xmm12
	vaddsd	%xmm2, %xmm2, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vdivsd	.Lc6(%rip), %xmm12, %xmm12
	vmulsd	%xmm12, %xmm6, %xmm6
	/* q2 = (2 s1 + 5 s2 - s3)/6 */
	vaddsd	%xmm1, %xmm1, %xmm12
	vmovsd	.Lc5(%rip), %xmm13
	vmulsd	%xmm2, %xmm13, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vsubsd	%xmm3, %xmm12, %xmm12
	vdivsd	.Lc6(%rip), %xmm12, %xmm12
	vmulsd	%xmm12, %xmm7, %xmm7
	/* q3 = (11 s2 - 7 s3 + 2 s4)/6 */
	vmovsd	.Lc11(%rip), %xmm12
	vmulsd	%xmm2, %xmm12, %xmm12
	vmovsd	.Lc7(%rip), %xmm13
	vmulsd	%xmm3, %xmm13, %xmm13
	vsubsd	%xmm13, %xmm12, %xmm12
	vaddsd	%xmm4, %xmm4, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vdivsd	.Lc6(%rip), %xmm12, %xmm12
	vmulsd	%xmm12, %xmm8, %xmm8
	vaddsd	%xmm7, %xmm6, %xmm6
	vaddsd	%xmm8, %xmm6, %xmm6
	vdivsd	%xmm9, %xmm6, %xmm6		/* left value */
	vmulsd	%xmm15, %xmm6, %xmm6
	vmulsd	%xmm14, %xmm2, %xmm12
	vaddsd	%xmm12, %xmm6, %xmm6		/* flattened */

	/* monotonicity check */
	vsubsd	%xmm2, %xmm5, %xmm12
	vsubsd	%xmm6, %xmm2, %xmm13
	vmulsd	%xmm13, %xmm12, %xmm12
	vxorpd	%xmm13, %xmm13, %xmm13
	vcomisd	%xmm13, %xmm12
	ja	.Lkeep
	vmovapd	%xmm2, %xmm5
	vmovapd	%xmm2, %xmm6
.Lkeep:
	/* floors on density and pressure */
	testq	%r9, %r9
	jnz	.Lnotdens
	vmaxsd	392(%rsp), %xmm5, %xmm5
	vmaxsd	392(%rsp), %xmm6, %xmm6
	jmp	.Lstoreval
.Lnotdens:
	cmpq	$32, %r9
	jne	.Lstoreval
	vmaxsd	400(%rsp), %xmm5, %xmm5
	vmaxsd	400(%rsp), %xmm6, %xmm6
.Lstoreval:
	vmovsd	%xmm5,   (%r12,%r9)		/* right-face state */
	vmovsd	%xmm6, 56(%r12,%r9)		/* left-face state  */
	addq	$8, %r9
	cmpq	$56, %r9
	jne	.Lvarloop

	/* ---------------- face work (only for i >= 1) ------------------ */
	testq	%r15, %r15
	jz	.Lnoface

	movq	%r13, %r10			/* left  state = prev right */
	leaq	56(%r12), %r11			/* right state = cur  left  */

	/* tiny test */
	vmovsd	(%r10), %xmm0
	vminsd	(%r11), %xmm0, %xmm0
	vminsd	32(%r10), %xmm0, %xmm0
	vminsd	32(%r11), %xmm0, %xmm0
	vcomisd	384(%rsp), %xmm0
	jb	.Lzeroflux

	/* ---- left side : UL, FL, aL ---- */
	vmovsd	   (%r10), %xmm0
	vmovsd	  8(%r10), %xmm1
	vmovsd	 16(%r10), %xmm2
	vmovsd	 24(%r10), %xmm3
	vmovsd	 32(%r10), %xmm4
	vmovsd	%xmm0, 304(%rsp)
	vmulsd	%xmm0, %xmm1, %xmm5
	vmovsd	%xmm5, 312(%rsp)
	vmulsd	%xmm0, %xmm2, %xmm6
	vmovsd	%xmm6, 320(%rsp)
	vmulsd	%xmm0, %xmm3, %xmm7
	vmovsd	%xmm7, 328(%rsp)
	vmulsd	%xmm1, %xmm1, %xmm8
	vmulsd	%xmm2, %xmm2, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm3, %xmm3, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm0, %xmm8, %xmm8
	vmulsd	.Lhalf(%rip), %xmm8, %xmm8
	vaddsd	48(%r10), %xmm8, %xmm8
	vmovsd	%xmm8, 336(%rsp)
	vmovsd	%xmm5, 224(%rsp)
	vmulsd	%xmm1, %xmm5, %xmm9
	vaddsd	%xmm4, %xmm9, %xmm9
	vmovsd	%xmm9, 232(%rsp)
	vmulsd	%xmm1, %xmm6, %xmm9
	vmovsd	%xmm9, 240(%rsp)
	vmulsd	%xmm1, %xmm7, %xmm9
	vmovsd	%xmm9, 248(%rsp)
	vaddsd	%xmm4, %xmm8, %xmm9
	vmulsd	%xmm1, %xmm9, %xmm9
	vmovsd	%xmm9, 256(%rsp)
	vmovsd	40(%r10), %xmm10
	vmulsd	%xmm4, %xmm10, %xmm10
	vdivsd	%xmm0, %xmm10, %xmm10
	vsqrtsd	%xmm10, %xmm10, %xmm10
	vmovsd	%xmm10, 416(%rsp)

	/* ---- right side : UR, FR, aR ---- */
	vmovsd	   (%r11), %xmm0
	vmovsd	  8(%r11), %xmm1
	vmovsd	 16(%r11), %xmm2
	vmovsd	 24(%r11), %xmm3
	vmovsd	 32(%r11), %xmm4
	vmovsd	%xmm0, 344(%rsp)
	vmulsd	%xmm0, %xmm1, %xmm5
	vmovsd	%xmm5, 352(%rsp)
	vmulsd	%xmm0, %xmm2, %xmm6
	vmovsd	%xmm6, 360(%rsp)
	vmulsd	%xmm0, %xmm3, %xmm7
	vmovsd	%xmm7, 368(%rsp)
	vmulsd	%xmm1, %xmm1, %xmm8
	vmulsd	%xmm2, %xmm2, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm3, %xmm3, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm0, %xmm8, %xmm8
	vmulsd	.Lhalf(%rip), %xmm8, %xmm8
	vaddsd	48(%r11), %xmm8, %xmm8
	vmovsd	%xmm8, 376(%rsp)
	vmovsd	%xmm5, 264(%rsp)
	vmulsd	%xmm1, %xmm5, %xmm9
	vaddsd	%xmm4, %xmm9, %xmm9
	vmovsd	%xmm9, 272(%rsp)
	vmulsd	%xmm1, %xmm6, %xmm9
	vmovsd	%xmm9, 280(%rsp)
	vmulsd	%xmm1, %xmm7, %xmm9
	vmovsd	%xmm9, 288(%rsp)
	vaddsd	%xmm4, %xmm8, %xmm9
	vmulsd	%xmm1, %xmm9, %xmm9
	vmovsd	%xmm9, 296(%rsp)
	vmovsd	40(%r11), %xmm10
	vmulsd	%xmm4, %xmm10, %xmm10
	vdivsd	%xmm0, %xmm10, %xmm10
	vsqrtsd	%xmm10, %xmm10, %xmm10
	vmovsd	%xmm10, 424(%rsp)

	/* ---- wave speeds ---- */
	vmovsd	8(%r10), %xmm0			/* uL */
	vmovsd	416(%rsp), %xmm1		/* aL */
	vmovsd	8(%r11), %xmm2			/* uR */
	vmovsd	424(%rsp), %xmm3		/* aR */
	vsubsd	%xmm1, %xmm0, %xmm4
	vsubsd	%xmm3, %xmm2, %xmm5
	vminsd	%xmm5, %xmm4, %xmm8		/* SL */
	vaddsd	%xmm1, %xmm0, %xmm6
	vaddsd	%xmm3, %xmm2, %xmm7
	vmaxsd	%xmm7, %xmm6, %xmm9		/* SR */
	vxorpd	%xmm0, %xmm0, %xmm0

	testq	%rcx, %rcx
	jz	.Lhllc
	movq	(%rbp), %rax
	orq	8(%rbp), %rax
	jz	.Lhllc

	/* ------------- HLL ------------- */
	vcomisd	%xmm0, %xmm8
	ja	.LcopyFL
	vcomisd	%xmm0, %xmm9
	jb	.LcopyFR
	vsubsd	%xmm8, %xmm9, %xmm10		/* SR - SL */
	vmulsd	%xmm8, %xmm9, %xmm11		/* SR * SL */
	xorq	%rax, %rax
.Lhllloop:
	vmovsd	224(%rsp,%rax), %xmm1
	vmulsd	%xmm9, %xmm1, %xmm1
	vmovsd	264(%rsp,%rax), %xmm2
	vmulsd	%xmm8, %xmm2, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vmovsd	344(%rsp,%rax), %xmm3
	vsubsd	304(%rsp,%rax), %xmm3, %xmm3
	vmulsd	%xmm11, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1
	vdivsd	%xmm10, %xmm1, %xmm1
	vmovsd	%xmm1, (%r14,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jne	.Lhllloop
	jmp	.Lvisc

	/* ------------- HLLC ------------- */
.Lhllc:
	vcomisd	%xmm0, %xmm8
	jae	.LcopyFL
	vcomisd	%xmm0, %xmm9
	jb	.LcopyFR
	vmovsd	8(%r10), %xmm1			/* uL */
	vsubsd	%xmm1, %xmm8, %xmm2
	vmulsd	(%r10), %xmm2, %xmm2		/* mL */
	vmovsd	8(%r11), %xmm3			/* uR */
	vsubsd	%xmm3, %xmm9, %xmm4
	vmulsd	(%r11), %xmm4, %xmm4		/* mR */
	vmulsd	%xmm3, %xmm4, %xmm5		/* mR uR */
	vmulsd	%xmm1, %xmm2, %xmm6		/* mL uL */
	vsubsd	%xmm6, %xmm5, %xmm5
	vaddsd	32(%r10), %xmm5, %xmm5
	vsubsd	32(%r11), %xmm5, %xmm5
	vsubsd	%xmm2, %xmm4, %xmm7		/* mR - mL */
	vdivsd	%xmm7, %xmm5, %xmm5		/* qs */
	vsubsd	%xmm1, %xmm5, %xmm6
	vmulsd	%xmm2, %xmm6, %xmm6
	vaddsd	32(%r10), %xmm6, %xmm6		/* ps */
	vcomisd	%xmm0, %xmm5
	jb	.LsideR
	movq	%r10, %rax
	vmovapd	%xmm8, %xmm10			/* S = SL */
	movq	$304, %r9
	jmp	.Lstar
.LsideR:
	movq	%r11, %rax
	vmovapd	%xmm9, %xmm10			/* S = SR */
	movq	$344, %r9
.Lstar:
	addq	%rsp, %r9			/* &U of chosen side  */
	vmovsd	8(%rax), %xmm1			/* u */
	vsubsd	%xmm1, %xmm10, %xmm11		/* k = S - u */
	vsubsd	%xmm5, %xmm10, %xmm12		/* d = S - qs */
	vmovsd	(%rax), %xmm0
	vmulsd	%xmm11, %xmm0, %xmm0
	vdivsd	%xmm12, %xmm0, %xmm0		/* rho k / d */
	vmovsd	16(%rax), %xmm2
	vmovsd	24(%rax), %xmm3
	/* component 0 */
	vsubsd	(%r9), %xmm0, %xmm4
	vmulsd	%xmm10, %xmm4, %xmm4
	vaddsd	-80(%r9), %xmm4, %xmm4
	vmovsd	%xmm4, (%r14)
	/* component 1 */
	vmulsd	%xmm5, %xmm0, %xmm4
	vsubsd	8(%r9), %xmm4, %xmm4
	vmulsd	%xmm10, %xmm4, %xmm4
	vaddsd	-72(%r9), %xmm4, %xmm4
	vmovsd	%xmm4, 8(%r14)
	/* component 2 */
	vmulsd	%xmm2, %xmm0, %xmm4
	vsubsd	16(%r9), %xmm4, %xmm4
	vmulsd	%xmm10, %xmm4, %xmm4
	vaddsd	-64(%r9), %xmm4, %xmm4
	vmovsd	%xmm4, 16(%r14)
	/* component 3 */
	vmulsd	%xmm3, %xmm0, %xmm4
	vsubsd	24(%r9), %xmm4, %xmm4
	vmulsd	%xmm10, %xmm4, %xmm4
	vaddsd	-56(%r9), %xmm4, %xmm4
	vmovsd	%xmm4, 24(%r14)
	/* component 4 */
	vmovsd	32(%r9), %xmm4			/* E */
	vmulsd	%xmm11, %xmm4, %xmm4		/* E k */
	vmulsd	%xmm5, %xmm6, %xmm7		/* ps qs */
	vaddsd	%xmm7, %xmm4, %xmm4
	vmovsd	32(%rax), %xmm7			/* p */
	vmulsd	%xmm1, %xmm7, %xmm7		/* p u */
	vsubsd	%xmm7, %xmm4, %xmm4
	vdivsd	%xmm12, %xmm4, %xmm4
	vsubsd	32(%r9), %xmm4, %xmm4
	vmulsd	%xmm10, %xmm4, %xmm4
	vaddsd	-48(%r9), %xmm4, %xmm4
	vmovsd	%xmm4, 32(%r14)
	jmp	.Lvisc

.LcopyFL:
	movq	$224, %rax
	jmp	.Lcopy5
.LcopyFR:
	movq	$264, %rax
.Lcopy5:
	addq	%rsp, %rax
	vmovsd	(%rax), %xmm0
	vmovsd	%xmm0, (%r14)
	vmovsd	8(%rax), %xmm0
	vmovsd	%xmm0, 8(%r14)
	vmovsd	16(%rax), %xmm0
	vmovsd	%xmm0, 16(%r14)
	vmovsd	24(%rax), %xmm0
	vmovsd	%xmm0, 24(%r14)
	vmovsd	32(%rax), %xmm0
	vmovsd	%xmm0, 32(%r14)
	jmp	.Lvisc

.Lzeroflux:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14)
	vmovsd	%xmm0, 8(%r14)
	vmovsd	%xmm0, 16(%r14)
	vmovsd	%xmm0, 24(%r14)
	vmovsd	%xmm0, 32(%r14)

	/* ---------------- step 4 : artificial viscosity ---------------- */
.Lvisc:
	cmpq	$0, 456(%rsp)
	je	.Lnovisc
	vmovsd	64(%rbx), %xmm0			/* uA (cell f-1) */
	vsubsd	120(%rbx), %xmm0, %xmm0		/* uA - uB */
	vxorpd	%xmm1, %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	408(%rsp), %xmm0, %xmm0		/* nu */

	vmovsd	56(%rbx),  %xmm1		/* rhoA */
	vmovsd	112(%rbx), %xmm2		/* rhoB */
	/* mass */
	vsubsd	%xmm2, %xmm1, %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	(%r14), %xmm3, %xmm3
	vmovsd	%xmm3, (%r14)
	/* x momentum */
	vmovsd	64(%rbx),  %xmm4		/* uA */
	vmulsd	%xmm1, %xmm4, %xmm3
	vmovsd	120(%rbx), %xmm5		/* uB */
	vmulsd	%xmm2, %xmm5, %xmm11
	vsubsd	%xmm11, %xmm3, %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	8(%r14), %xmm3, %xmm3
	vmovsd	%xmm3, 8(%r14)
	/* y momentum */
	vmovsd	72(%rbx),  %xmm6		/* vA */
	vmulsd	%xmm1, %xmm6, %xmm3
	vmovsd	128(%rbx), %xmm7		/* vB */
	vmulsd	%xmm2, %xmm7, %xmm11
	vsubsd	%xmm11, %xmm3, %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	16(%r14), %xmm3, %xmm3
	vmovsd	%xmm3, 16(%r14)
	/* z momentum */
	vmovsd	80(%rbx),  %xmm8		/* wA */
	vmulsd	%xmm1, %xmm8, %xmm3
	vmovsd	136(%rbx), %xmm9		/* wB */
	vmulsd	%xmm2, %xmm9, %xmm11
	vsubsd	%xmm11, %xmm3, %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	24(%r14), %xmm3, %xmm3
	vmovsd	%xmm3, 24(%r14)
	/* energy */
	vmulsd	%xmm4, %xmm4, %xmm3
	vmulsd	%xmm6, %xmm6, %xmm10
	vaddsd	%xmm10, %xmm3, %xmm3
	vmulsd	%xmm8, %xmm8, %xmm10
	vaddsd	%xmm10, %xmm3, %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vmulsd	.Lhalf(%rip), %xmm3, %xmm3
	vaddsd	104(%rbx), %xmm3, %xmm3		/* EA */
	vmulsd	%xmm5, %xmm5, %xmm10
	vmulsd	%xmm7, %xmm7, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	vmulsd	%xmm9, %xmm9, %xmm11
	vaddsd	%xmm11, %xmm10, %xmm10
	vmulsd	%xmm2, %xmm10, %xmm10
	vmulsd	.Lhalf(%rip), %xmm10, %xmm10
	vaddsd	160(%rbx), %xmm10, %xmm10	/* EB */
	vsubsd	%xmm10, %xmm3, %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vaddsd	32(%r14), %xmm3, %xmm3
	vmovsd	%xmm3, 32(%r14)
.Lnovisc:
	addq	$40, %r14
	addq	$8,  %rbp

.Lnoface:
	xchgq	%r12, %r13
	addq	$56, %rbx
	incq	%r15
	cmpq	%rsi, %r15
	jb	.Lcellloop

	addq	$472, %rsp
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
.Labs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align 8
.Lone:		.double 1.0
.Lhalf:		.double 0.5
.Lquarter:	.double 0.25
.Lc3:		.double 3.0
.Lc4:		.double 4.0
.Lc5:		.double 5.0
.Lc6:		.double 6.0
.Lc7:		.double 7.0
.Lc11:		.double 11.0
.Lc12:		.double 12.0
.Lc13:		.double 13.0
.Lc01:		.double 0.1
.Lc03:		.double 0.3
.Lc06:		.double 0.6
.Lc085:		.double 0.85
.Lc075:		.double 0.75
.Lc010:		.double 0.10
.Lc050:		.double 0.50
.Ltiny99:	.double 1e-99
.Leps:		.double 1e-36
	.section .note.GNU-stack,"",@progbits
