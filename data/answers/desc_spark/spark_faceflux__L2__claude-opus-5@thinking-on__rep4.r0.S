/* spark_faceflux  --  x86-64 System V, GNU as, AT&T syntax
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)
 *
 * rdi=n  rsi=q  rdx=shock  rcx=hybrid  r8=flux
 * xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc
 *
 * Register usage inside:
 *   rbx = cell index C          rbp = local frame base
 *   r12 = &shock[1] (cell 0)    r13 = &q[7*4] (cell 0)
 *   r14 = flux                  r15 = n
 *
 * Frame layout (relative to rbp):
 *    0  ft0 (f~_{C-1})      8  ft1 (f~_C)      16 ft2 (f~_{C+1})
 *   24  f_C                32  1-f_C
 *   40  prev_plus[7]       96  cur_plus[7]    152 cur_minus[7]
 *  208  L[7]              264  R[7]
 *  320  FL[5]             360  FR[5]
 *  400  UL[5]             440  UR[5]
 *  480  US[5]             520  FOUT[5]
 *  560  tiny  568 smalldens  576 smallpres  584 cvisc  592 hybrid
 *  600  SL    608 SR         616 qstar      624 pstar
 *  632  EL    640 ER         648 cL         656 cR     664 nu
 *  672  NL    680 NR
 *  704  WA[5] 744 WB[5]
 */

	.text
	.globl	spark_faceflux
	.type	spark_faceflux,@function

/* ------------------------------------------------------------------ */
/* macros                                                              */
/* ------------------------------------------------------------------ */

/* if (0 < x && x < tiny) goto zero-flux.  xmm1 = tiny, xmm2 = 0 */
.macro TINYCHK off
	vmovsd	\off(%rbp), %xmm0
	vucomisd %xmm2, %xmm0
	jbe	9f
	vucomisd %xmm1, %xmm0
	jb	.Lzeroflux
9:
.endm

/* one side: sound speed, total energy, conserved vector, physical flux */
.macro SIDE soff, uoff, foff, eoff, coff
	vmovsd	\soff+0(%rbp), %xmm0		/* rho   */
	vmovsd	\soff+8(%rbp), %xmm1		/* u     */
	vmovsd	\soff+16(%rbp), %xmm2		/* v     */
	vmovsd	\soff+24(%rbp), %xmm3		/* w     */
	vmovsd	\soff+32(%rbp), %xmm4		/* p     */
	vmovsd	\soff+40(%rbp), %xmm5		/* gamma */
	vmovsd	\soff+48(%rbp), %xmm6		/* eps   */
	vmulsd	%xmm4, %xmm5, %xmm7
	vdivsd	%xmm0, %xmm7, %xmm7
	vsqrtsd	%xmm7, %xmm7, %xmm7
	vmovsd	%xmm7, \coff(%rbp)
	vmulsd	%xmm1, %xmm1, %xmm8
	vmulsd	%xmm2, %xmm2, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm3, %xmm3, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	.LChalf(%rip), %xmm8, %xmm8
	vmulsd	%xmm0, %xmm8, %xmm8
	vaddsd	%xmm6, %xmm8, %xmm8		/* E */
	vmovsd	%xmm8, \eoff(%rbp)
	vmovsd	%xmm0, \uoff+0(%rbp)
	vmulsd	%xmm0, %xmm1, %xmm9		/* m = rho*u */
	vmovsd	%xmm9, \uoff+8(%rbp)
	vmulsd	%xmm0, %xmm2, %xmm10
	vmovsd	%xmm10, \uoff+16(%rbp)
	vmulsd	%xmm0, %xmm3, %xmm11
	vmovsd	%xmm11, \uoff+24(%rbp)
	vmovsd	%xmm8, \uoff+32(%rbp)
	vmovsd	%xmm9, \foff+0(%rbp)
	vmulsd	%xmm1, %xmm9, %xmm12
	vaddsd	%xmm4, %xmm12, %xmm12
	vmovsd	%xmm12, \foff+8(%rbp)
	vmulsd	%xmm2, %xmm9, %xmm12
	vmovsd	%xmm12, \foff+16(%rbp)
	vmulsd	%xmm3, %xmm9, %xmm12
	vmovsd	%xmm12, \foff+24(%rbp)
	vaddsd	%xmm4, %xmm8, %xmm12
	vmulsd	%xmm1, %xmm12, %xmm12
	vmovsd	%xmm12, \foff+32(%rbp)
.endm

/* HLLC star state of one side and F = F_s + S_s (U*_s - U_s) */
.macro HLLCSTAR soff2, soff, noff, eoff, uoff, foff
	vmovsd	\soff2(%rbp), %xmm0		/* S */
	vsubsd	616(%rbp), %xmm0, %xmm10	/* D = S - q* */
	vmovsd	\soff+0(%rbp), %xmm11
	vmulsd	\noff(%rbp), %xmm11, %xmm11	/* rho*N */
	vdivsd	%xmm10, %xmm11, %xmm11		/* k = rho*N/D */
	vmovsd	%xmm11, 480(%rbp)
	vmovsd	616(%rbp), %xmm12		/* q* */
	vmulsd	%xmm12, %xmm11, %xmm13
	vmovsd	%xmm13, 488(%rbp)
	vmulsd	\soff+16(%rbp), %xmm11, %xmm13
	vmovsd	%xmm13, 496(%rbp)
	vmulsd	\soff+24(%rbp), %xmm11, %xmm13
	vmovsd	%xmm13, 504(%rbp)
	vmovsd	\eoff(%rbp), %xmm13		/* E */
	vmulsd	\noff(%rbp), %xmm13, %xmm13
	vmovsd	624(%rbp), %xmm14		/* p* */
	vmulsd	%xmm12, %xmm14, %xmm14
	vaddsd	%xmm14, %xmm13, %xmm13
	vmovsd	\soff+32(%rbp), %xmm14		/* p */
	vmulsd	\soff+8(%rbp), %xmm14, %xmm14	/* p*u */
	vsubsd	%xmm14, %xmm13, %xmm13
	vdivsd	%xmm10, %xmm13, %xmm13
	vmovsd	%xmm13, 512(%rbp)
	xorl	%r10d, %r10d
8:	vmovsd	480(%rbp,%r10), %xmm4
	vsubsd	\uoff(%rbp,%r10), %xmm4, %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vaddsd	\foff(%rbp,%r10), %xmm4, %xmm4
	vmovsd	%xmm4, 520(%rbp,%r10)
	addq	$8, %r10
	cmpq	$40, %r10
	jb	8b
.endm

/* viscosity conserved vector of an unreconstructed cell */
.macro WVEC base, disp, out
	vmovsd	\disp+0(\base), %xmm2
	vmovsd	\disp+8(\base), %xmm3
	vmovsd	\disp+16(\base), %xmm4
	vmovsd	\disp+24(\base), %xmm5
	vmovsd	\disp+48(\base), %xmm6
	vmulsd	%xmm3, %xmm3, %xmm7
	vmulsd	%xmm4, %xmm4, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm5, %xmm5, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	.LChalf(%rip), %xmm7, %xmm7
	vmulsd	%xmm2, %xmm7, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7
	vmovsd	%xmm2, \out+0(%rbp)
	vmulsd	%xmm2, %xmm3, %xmm8
	vmovsd	%xmm8, \out+8(%rbp)
	vmulsd	%xmm2, %xmm4, %xmm8
	vmovsd	%xmm8, \out+16(%rbp)
	vmulsd	%xmm2, %xmm5, %xmm8
	vmovsd	%xmm8, \out+24(%rbp)
	vmovsd	%xmm7, \out+32(%rbp)
.endm

/* ------------------------------------------------------------------ */
spark_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$1032, %rsp
	movq	%rsp, %rbp

	movq	%rdi, %r15			/* n */
	leaq	224(%rsi), %r13			/* &cell 0 */
	leaq	8(%rdx), %r12			/* &shock of cell 0 */
	movq	%rcx, 592(%rbp)			/* hybrid */
	movq	%r8, %r14			/* flux */
	vmovsd	%xmm0, 560(%rbp)		/* tiny */
	vmovsd	%xmm1, 568(%rbp)		/* smalldens */
	vmovsd	%xmm2, 576(%rbp)		/* smallpres */
	vmovsd	%xmm3, 584(%rbp)		/* cvisc */

	/* initial flattening window: f~(-2), f~(-1), f~(0) */
	movq	$-2, %rax
	call	.Lftilde
	vmovsd	%xmm0, 0(%rbp)
	movq	$-1, %rax
	call	.Lftilde
	vmovsd	%xmm0, 8(%rbp)
	xorl	%eax, %eax
	call	.Lftilde
	vmovsd	%xmm0, 16(%rbp)

	movq	$-1, %rbx

/* ================= loop over cells C = -1 .. n ==================== */
.Lcell:
	vmovsd	0(%rbp), %xmm0
	vminsd	8(%rbp), %xmm0, %xmm0
	vminsd	16(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, 24(%rbp)			/* f_C */
	vmovsd	.LC1(%rip), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, 32(%rbp)			/* 1 - f_C */

	call	.Lrecon				/* -> cur_plus, cur_minus */

	testq	%rbx, %rbx
	js	.Lnoface

/* -------------------- face f = C ---------------------------------- */
	/* L <- prev_plus , R <- cur_minus */
	vmovupd	40(%rbp), %ymm0
	vmovupd	%ymm0, 208(%rbp)
	vmovupd	72(%rbp), %xmm0
	vmovupd	%xmm0, 240(%rbp)
	vmovsd	88(%rbp), %xmm0
	vmovsd	%xmm0, 256(%rbp)
	vmovupd	152(%rbp), %ymm0
	vmovupd	%ymm0, 264(%rbp)
	vmovupd	184(%rbp), %xmm0
	vmovupd	%xmm0, 296(%rbp)
	vmovsd	200(%rbp), %xmm0
	vmovsd	%xmm0, 312(%rbp)

	/* floors on density and pressure */
	vmovsd	568(%rbp), %xmm14
	vmovsd	576(%rbp), %xmm15
	vmovsd	208(%rbp), %xmm0
	vmaxsd	%xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, 208(%rbp)
	vmovsd	240(%rbp), %xmm0
	vmaxsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, 240(%rbp)
	vmovsd	264(%rbp), %xmm0
	vmaxsd	%xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, 264(%rbp)
	vmovsd	296(%rbp), %xmm0
	vmaxsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, 296(%rbp)

	/* vacuum / tiny test */
	vmovsd	560(%rbp), %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	TINYCHK	208
	TINYCHK	240
	TINYCHK	264
	TINYCHK	296

	SIDE	208, 400, 320, 632, 648		/* left  */
	SIDE	264, 440, 360, 640, 656		/* right */

	/* signal speeds */
	vmovsd	216(%rbp), %xmm0		/* uL */
	vmovsd	648(%rbp), %xmm1		/* cL */
	vmovsd	272(%rbp), %xmm2		/* uR */
	vmovsd	656(%rbp), %xmm3		/* cR */
	vsubsd	%xmm1, %xmm0, %xmm4
	vsubsd	%xmm3, %xmm2, %xmm5
	vminsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, 600(%rbp)		/* SL */
	vaddsd	%xmm1, %xmm0, %xmm6
	vaddsd	%xmm3, %xmm2, %xmm7
	vmaxsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, 608(%rbp)		/* SR */

	cmpq	$0, 592(%rbp)
	je	.Lhllc
	movq	(%r12,%rbx,8), %rax		/* shock of cell f   */
	orq	-8(%r12,%rbx,8), %rax		/* shock of cell f-1 */
	jz	.Lhllc

	/* ---- hybrid HLL ---- */
	vmovsd	600(%rbp), %xmm0
	vmovsd	608(%rbp), %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vucomisd %xmm2, %xmm0
	ja	.Lcopy_FL
	vucomisd %xmm2, %xmm1
	jb	.Lcopy_FR
	vsubsd	%xmm0, %xmm1, %xmm3		/* SR - SL */
	xorl	%r10d, %r10d
.Lhllavg:
	vmovsd	320(%rbp,%r10), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4		/* SR*FL */
	vmovsd	360(%rbp,%r10), %xmm5
	vmulsd	%xmm0, %xmm5, %xmm5		/* SL*FR */
	vsubsd	%xmm5, %xmm4, %xmm4
	vmovsd	440(%rbp,%r10), %xmm6
	vsubsd	400(%rbp,%r10), %xmm6, %xmm6	/* UR-UL */
	vmulsd	%xmm1, %xmm6, %xmm6
	vmulsd	%xmm0, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vdivsd	%xmm3, %xmm4, %xmm4
	vmovsd	%xmm4, 520(%rbp,%r10)
	addq	$8, %r10
	cmpq	$40, %r10
	jb	.Lhllavg
	jmp	.Lvisc

	/* ---- HLLC ---- */
.Lhllc:
	vmovsd	600(%rbp), %xmm0
	vmovsd	608(%rbp), %xmm1
	vxorpd	%xmm2, %xmm2, %xmm2
	vucomisd %xmm2, %xmm0
	jae	.Lcopy_FL			/* SL >= 0 */
	vsubsd	216(%rbp), %xmm0, %xmm3		/* NL */
	vmovsd	%xmm3, 672(%rbp)
	vsubsd	272(%rbp), %xmm1, %xmm4		/* NR */
	vmovsd	%xmm4, 680(%rbp)
	vmovsd	264(%rbp), %xmm5
	vmulsd	%xmm4, %xmm5, %xmm5		/* rhoR*NR */
	vmovsd	208(%rbp), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6		/* rhoL*NL */
	vsubsd	%xmm6, %xmm5, %xmm7		/* denominator */
	vmulsd	272(%rbp), %xmm5, %xmm8
	vmulsd	216(%rbp), %xmm6, %xmm9
	vsubsd	%xmm9, %xmm8, %xmm8
	vaddsd	240(%rbp), %xmm8, %xmm8
	vsubsd	296(%rbp), %xmm8, %xmm8
	vdivsd	%xmm7, %xmm8, %xmm8		/* q* */
	vmovsd	%xmm8, 616(%rbp)
	vsubsd	216(%rbp), %xmm8, %xmm9
	vmulsd	%xmm6, %xmm9, %xmm9
	vaddsd	240(%rbp), %xmm9, %xmm9
	vmovsd	%xmm9, 624(%rbp)		/* p* */
	vucomisd %xmm2, %xmm8
	jae	.Lhllc_L			/* q* >= 0 */
	vucomisd %xmm2, %xmm1
	jb	.Lcopy_FR			/* SR < 0 */
	jmp	.Lhllc_R

.Lhllc_L:
	HLLCSTAR 600, 208, 672, 632, 400, 320
	jmp	.Lvisc
.Lhllc_R:
	HLLCSTAR 608, 264, 680, 640, 440, 360
	jmp	.Lvisc

.Lcopy_FL:
	vmovupd	320(%rbp), %ymm0
	vmovupd	%ymm0, 520(%rbp)
	vmovsd	352(%rbp), %xmm0
	vmovsd	%xmm0, 552(%rbp)
	jmp	.Lvisc
.Lcopy_FR:
	vmovupd	360(%rbp), %ymm0
	vmovupd	%ymm0, 520(%rbp)
	vmovsd	392(%rbp), %xmm0
	vmovsd	%xmm0, 552(%rbp)
	jmp	.Lvisc
.Lzeroflux:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovupd	%xmm0, 520(%rbp)
	vmovupd	%xmm0, 536(%rbp)
	vmovsd	%xmm0, 552(%rbp)

	/* ---- artificial viscosity and store ---- */
.Lvisc:
	movq	%rbx, %rax
	imulq	$56, %rax, %rax
	leaq	(%r13,%rax), %rcx		/* cell B = f   */
	vmovsd	-48(%rcx), %xmm0		/* u of cell A  */
	vsubsd	8(%rcx), %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	584(%rbp), %xmm0, %xmm0		/* nu */
	vmovsd	%xmm0, 664(%rbp)
	WVEC	%rcx, -56, 704
	WVEC	%rcx, 0, 744
	vmovsd	664(%rbp), %xmm0
	leaq	(%rbx,%rbx,4), %rax
	leaq	(%r14,%rax,8), %rdx		/* &flux[5*f] */
	xorl	%r10d, %r10d
.Lvloop:
	vmovsd	704(%rbp,%r10), %xmm1
	vsubsd	744(%rbp,%r10), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	520(%rbp,%r10), %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx,%r10)
	addq	$8, %r10
	cmpq	$40, %r10
	jb	.Lvloop

/* -------------------- end of face --------------------------------- */
.Lnoface:
	/* prev_plus <- cur_plus */
	vmovupd	96(%rbp), %ymm0
	vmovupd	%ymm0, 40(%rbp)
	vmovupd	128(%rbp), %xmm0
	vmovupd	%xmm0, 72(%rbp)
	vmovsd	144(%rbp), %xmm0
	vmovsd	%xmm0, 88(%rbp)

	cmpq	%r15, %rbx
	jge	.Ldone
	vmovsd	8(%rbp), %xmm0
	vmovsd	%xmm0, 0(%rbp)
	vmovsd	16(%rbp), %xmm0
	vmovsd	%xmm0, 8(%rbp)
	incq	%rbx
	leaq	1(%rbx), %rax
	call	.Lftilde
	vmovsd	%xmm0, 16(%rbp)
	jmp	.Lcell

.Ldone:
	vzeroupper
	addq	$1032, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

/* ------------------------------------------------------------------ */
/* f~_j  :  in rax = j , out xmm0                                      */
/* ------------------------------------------------------------------ */
.Lftilde:
	imulq	$56, %rax, %rax
	leaq	(%r13,%rax), %rcx
	vmovsd	88(%rcx), %xmm0			/* p_{j+1} */
	vsubsd	-24(%rcx), %xmm0, %xmm0		/* - p_{j-1} */
	vandpd	.LCabs(%rip), %xmm0, %xmm0	/* dp */
	vmovsd	144(%rcx), %xmm1		/* p_{j+2} */
	vsubsd	-80(%rcx), %xmm1, %xmm1		/* - p_{j-2} */
	vandpd	.LCabs(%rip), %xmm1, %xmm1
	vmaxsd	.LCeta(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* b */
	vmovsd	40(%rcx), %xmm3			/* gamma */
	vmulsd	32(%rcx), %xmm3, %xmm3		/* gamma*p */
	vdivsd	%xmm3, %xmm0, %xmm0		/* Z */
	vmovsd	.LC085(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vdivsd	.LCda(%rip), %xmm4, %xmm4
	vminsd	.LC1(%rip), %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4		/* a */
	vmovsd	64(%rcx), %xmm6			/* u_{j+1} */
	vucomisd -48(%rcx), %xmm6		/* vs u_{j-1} */
	jae	.Lft_one
	vmovsd	.LC075(%rip), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1		/* 0.75 - Z */
	vaddsd	%xmm1, %xmm1, %xmm1		/* /0.5 */
	vminsd	.LC1(%rip), %xmm1, %xmm1
	vmaxsd	%xmm4, %xmm1, %xmm0
	ret
.Lft_one:
	vmovsd	.LC1(%rip), %xmm0
	ret

/* ------------------------------------------------------------------ */
/* WENO reconstruction of cell rbx -> cur_plus / cur_minus             */
/* ------------------------------------------------------------------ */
.Lrecon:
	movq	%rbx, %rax
	imulq	$56, %rax, %rax
	leaq	(%r13,%rax), %rcx
	xorl	%r10d, %r10d
.Lrecon_v:
	vmovsd	-112(%rcx,%r10), %xmm0		/* a = q_{-2} */
	vmovsd	-56(%rcx,%r10), %xmm1		/* b = q_{-1} */
	vmovsd	(%rcx,%r10), %xmm2		/* c = q_0    */
	vmovsd	56(%rcx,%r10), %xmm3		/* d = q_{+1} */
	vmovsd	112(%rcx,%r10), %xmm4		/* e = q_{+2} */

	/* beta1 -> xmm6 */
	vaddsd	%xmm1, %xmm1, %xmm5
	vsubsd	%xmm5, %xmm0, %xmm6
	vaddsd	%xmm2, %xmm6, %xmm6
	vmulsd	%xmm6, %xmm6, %xmm6
	vmulsd	.LC13_12(%rip), %xmm6, %xmm6
	vaddsd	%xmm5, %xmm5, %xmm7
	vsubsd	%xmm7, %xmm0, %xmm7
	vmulsd	.LC3(%rip), %xmm2, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	.LC0_25(%rip), %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6

	/* beta2 -> xmm7 */
	vaddsd	%xmm2, %xmm2, %xmm7
	vsubsd	%xmm7, %xmm1, %xmm7
	vaddsd	%xmm3, %xmm7, %xmm7
	vmulsd	%xmm7, %xmm7, %xmm7
	vmulsd	.LC13_12(%rip), %xmm7, %xmm7
	vsubsd	%xmm3, %xmm1, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.LC0_25(%rip), %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7

	/* beta3 -> xmm8 */
	vaddsd	%xmm3, %xmm3, %xmm8
	vsubsd	%xmm8, %xmm2, %xmm8
	vaddsd	%xmm4, %xmm8, %xmm8
	vmulsd	%xmm8, %xmm8, %xmm8
	vmulsd	.LC13_12(%rip), %xmm8, %xmm8
	vmulsd	.LC3(%rip), %xmm2, %xmm9
	vmulsd	.LC4(%rip), %xmm3, %xmm10
	vsubsd	%xmm10, %xmm9, %xmm9
	vaddsd	%xmm4, %xmm9, %xmm9
	vmulsd	%xmm9, %xmm9, %xmm9
	vmulsd	.LC0_25(%rip), %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8

	/* tau5 -> xmm9 */
	vsubsd	%xmm8, %xmm6, %xmm9
	vandpd	.LCabs(%rip), %xmm9, %xmm9

	/* r_k = 1 + tau5/(beta_k + 1e-36) */
	vaddsd	.LCe36(%rip), %xmm6, %xmm10
	vdivsd	%xmm10, %xmm9, %xmm10
	vaddsd	.LC1(%rip), %xmm10, %xmm10
	vaddsd	.LCe36(%rip), %xmm7, %xmm11
	vdivsd	%xmm11, %xmm9, %xmm11
	vaddsd	.LC1(%rip), %xmm11, %xmm11
	vaddsd	.LCe36(%rip), %xmm8, %xmm12
	vdivsd	%xmm12, %xmm9, %xmm12
	vaddsd	.LC1(%rip), %xmm12, %xmm12

	/* ---- plus side ---- */
	vmulsd	.LC1_3(%rip), %xmm0, %xmm5
	vmulsd	.LC7_6(%rip), %xmm1, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmulsd	.LC11_6(%rip), %xmm2, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5		/* P1 */
	vmulsd	.LC5_6(%rip), %xmm2, %xmm6
	vmulsd	.LC1_6(%rip), %xmm1, %xmm13
	vsubsd	%xmm13, %xmm6, %xmm6
	vmulsd	.LC1_3(%rip), %xmm3, %xmm13
	vaddsd	%xmm13, %xmm6, %xmm6		/* P2 */
	vmulsd	.LC1_3(%rip), %xmm2, %xmm7
	vmulsd	.LC5_6(%rip), %xmm3, %xmm13
	vaddsd	%xmm13, %xmm7, %xmm7
	vmulsd	.LC1_6(%rip), %xmm4, %xmm13
	vsubsd	%xmm13, %xmm7, %xmm7		/* P3 */
	vmulsd	.LCg01(%rip), %xmm10, %xmm13
	vmulsd	.LCg06(%rip), %xmm11, %xmm14
	vmulsd	.LCg03(%rip), %xmm12, %xmm9
	vmulsd	%xmm13, %xmm5, %xmm5
	vmulsd	%xmm14, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm9, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm14, %xmm13, %xmm13
	vaddsd	%xmm9, %xmm13, %xmm13
	vdivsd	%xmm13, %xmm5, %xmm5
	vmulsd	24(%rbp), %xmm5, %xmm5
	vmulsd	32(%rbp), %xmm2, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5		/* q+ */

	/* ---- minus side ---- */
	vmulsd	.LC5_6(%rip), %xmm1, %xmm6
	vmulsd	.LC1_6(%rip), %xmm0, %xmm13
	vsubsd	%xmm13, %xmm6, %xmm6
	vmulsd	.LC1_3(%rip), %xmm2, %xmm13
	vaddsd	%xmm13, %xmm6, %xmm6		/* M1 */
	vmulsd	.LC1_3(%rip), %xmm1, %xmm7
	vmulsd	.LC5_6(%rip), %xmm2, %xmm13
	vaddsd	%xmm13, %xmm7, %xmm7
	vmulsd	.LC1_6(%rip), %xmm3, %xmm13
	vsubsd	%xmm13, %xmm7, %xmm7		/* M2 */
	vmulsd	.LC11_6(%rip), %xmm2, %xmm8
	vmulsd	.LC7_6(%rip), %xmm3, %xmm13
	vsubsd	%xmm13, %xmm8, %xmm8
	vmulsd	.LC1_3(%rip), %xmm4, %xmm13
	vaddsd	%xmm13, %xmm8, %xmm8		/* M3 */
	vmulsd	.LCg03(%rip), %xmm10, %xmm13
	vmulsd	.LCg06(%rip), %xmm11, %xmm14
	vmulsd	.LCg01(%rip), %xmm12, %xmm9
	vmulsd	%xmm13, %xmm6, %xmm6
	vmulsd	%xmm14, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm9, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm6, %xmm6
	vaddsd	%xmm14, %xmm13, %xmm13
	vaddsd	%xmm9, %xmm13, %xmm13
	vdivsd	%xmm13, %xmm6, %xmm6
	vmulsd	24(%rbp), %xmm6, %xmm6
	vmulsd	32(%rbp), %xmm2, %xmm7
	vaddsd	%xmm7, %xmm6, %xmm6		/* q- */

	/* monotonicity */
	vsubsd	%xmm2, %xmm5, %xmm7
	vsubsd	%xmm6, %xmm2, %xmm8
	vmulsd	%xmm8, %xmm7, %xmm7
	vxorpd	%xmm9, %xmm9, %xmm9
	vucomisd %xmm9, %xmm7
	ja	.Lrecon_ok
	vmovapd	%xmm2, %xmm5
	vmovapd	%xmm2, %xmm6
.Lrecon_ok:
	vmovsd	%xmm5, 96(%rbp,%r10)
	vmovsd	%xmm6, 152(%rbp,%r10)
	addq	$8, %r10
	cmpq	$56, %r10
	jb	.Lrecon_v
	ret

	.size	spark_faceflux, .-spark_faceflux

/* ------------------------------------------------------------------ */
	.section .rodata
	.align	16
.LCabs:	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LC1:	.double	1.0
.LChalf:
	.double	0.5
.LC3:	.double	3.0
.LC4:	.double	4.0
.LC0_25:
	.double	0.25
.LC13_12:
	.quad	0x3ff1555555555555		/* 13/12 */
.LC1_3:	.quad	0x3fd5555555555555		/* 1/3   */
.LC1_6:	.quad	0x3fc5555555555555		/* 1/6   */
.LC5_6:	.quad	0x3feaaaaaaaaaaaab		/* 5/6   */
.LC7_6:	.quad	0x3ff2aaaaaaaaaaab		/* 7/6   */
.LC11_6:
	.quad	0x3ffd555555555555		/* 11/6  */
.LCe36:	.double	1e-36
.LCeta:	.double	1e-99
.LCg01:	.double	0.1
.LCg06:	.double	0.6
.LCg03:	.double	0.3
.LC085:	.double	0.85
.LC075:	.double	0.75
.LCda:	.quad	0x3fb9999999999998		/* (double)0.85 - 0.75 */
	.section .note.GNU-stack,"",@progbits
