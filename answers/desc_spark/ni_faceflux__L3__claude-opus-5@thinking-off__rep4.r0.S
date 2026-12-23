/*
 * ni_faceflux  --  WENO-Z reconstruction with flattening, HLL/HLLC Riemann
 *                  solver and artificial viscosity.
 *
 *   void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                    double tiny, double smalldens, double smallpres,
 *                    double cvisc, double *flux);
 *
 *   rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
 *   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 *
 * x86-64 Linux, System V ABI, GNU as / AT&T syntax, SSE2 + AVX + AVX2 + FMA.
 */

	.section	.rodata
	.align	32
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.LC1:		.double	1.0
.LC0:		.double	0.0
.LChalf:	.double	0.5
.LCe99:		.double	1e-99
.LCe36:		.double	1e-36
.LC085:		.double	0.85
.LC010:		.double	0.10
.LC075:		.double	0.75
.LC050:		.double	0.50
.LC1312:	.double	1.0833333333333333333333333333333333333
.LC025:		.double	0.25
.LC2:		.double	2.0
.LC3:		.double	3.0
.LC4:		.double	4.0
.LC5:		.double	5.0
.LC7:		.double	7.0
.LC11:		.double	11.0
.LC6i:		.double	0.16666666666666666666666666666666666667
.LCw1:		.double	0.1
.LCw6:		.double	0.6
.LCw3:		.double	0.3

/* --------------------- stack frame layout (base %rbx) --------------------- */
	.set	OFF_PREVR,	0	/* 7 dbl : right-face state of cell c-1 */
	.set	OFF_CURL,	64	/* 7 dbl : left-face  state of cell c   */
	.set	OFF_CURR,	128	/* 7 dbl : right-face state of cell c   */
	.set	OFF_TINY,	192
	.set	OFF_SDENS,	200
	.set	OFF_SPRES,	208
	.set	OFF_CVISC,	216
	.set	OFF_FLAT,	224
	.set	OFF_N,		232
	.set	OFF_Q,		240
	.set	OFF_SHOCK,	248
	.set	OFF_HYB,	256
	.set	OFF_FLUX,	264
	.set	OFF_C,		272
	.set	OFF_T6,		328
	.set	OFF_UL,		336	/* 5 dbl */
	.set	OFF_FL,		376	/* 5 dbl */
	.set	OFF_UR,		416	/* 5 dbl */
	.set	OFF_FR,		456	/* 5 dbl */
	.set	OFF_CSL,	496
	.set	OFF_CSR,	504
	.set	OFF_SL,		512
	.set	OFF_SR,		520
	.set	OFF_QS,		528
	.set	OFF_PS,		536
	.set	FRAMESZ,	640

/* --- sound speed, conserved vector and physical flux for one face state --- */
	.macro	STATEPREP sp, ucons, uflux, csout
	vmovsd	0(\sp),%xmm0			/* rho   */
	vmovsd	8(\sp),%xmm1			/* u     */
	vmovsd	16(\sp),%xmm2			/* v     */
	vmovsd	24(\sp),%xmm3			/* w     */
	vmovsd	32(\sp),%xmm4			/* p     */
	vmovsd	40(\sp),%xmm5			/* gamma */
	vmovsd	48(\sp),%xmm6			/* eint  */
	vmulsd	%xmm4,%xmm5,%xmm7
	vdivsd	%xmm0,%xmm7,%xmm7
	vsqrtsd	%xmm7,%xmm7,%xmm7		/* a = sqrt(gamma p / rho) */
	vmovsd	%xmm7,\csout(%rbx)
	vmovsd	%xmm0,\ucons+0(%rbx)
	vmulsd	%xmm1,%xmm0,%xmm8		/* rho u */
	vmovsd	%xmm8,\ucons+8(%rbx)
	vmulsd	%xmm2,%xmm0,%xmm9		/* rho v */
	vmovsd	%xmm9,\ucons+16(%rbx)
	vmulsd	%xmm3,%xmm0,%xmm10		/* rho w */
	vmovsd	%xmm10,\ucons+24(%rbx)
	vmulsd	%xmm1,%xmm1,%xmm11
	vfmadd231sd	%xmm2,%xmm2,%xmm11
	vfmadd231sd	%xmm3,%xmm3,%xmm11
	vmulsd	.LChalf(%rip),%xmm11,%xmm11
	vmulsd	%xmm0,%xmm11,%xmm11
	vaddsd	%xmm6,%xmm11,%xmm11		/* E */
	vmovsd	%xmm11,\ucons+32(%rbx)
	vmulsd	%xmm1,%xmm0,%xmm12
	vmovsd	%xmm12,\uflux+0(%rbx)
	vmulsd	%xmm1,%xmm8,%xmm13
	vaddsd	%xmm4,%xmm13,%xmm13
	vmovsd	%xmm13,\uflux+8(%rbx)
	vmulsd	%xmm1,%xmm9,%xmm13
	vmovsd	%xmm13,\uflux+16(%rbx)
	vmulsd	%xmm1,%xmm10,%xmm13
	vmovsd	%xmm13,\uflux+24(%rbx)
	vaddsd	%xmm4,%xmm11,%xmm13
	vmulsd	%xmm1,%xmm13,%xmm13
	vmovsd	%xmm13,\uflux+32(%rbx)
	.endm

/* --- copy a 5-vector from frame slot \src to the flux slot at (%r14) --- */
	.macro	COPY5 src
	vmovsd	\src+0(%rbx),%xmm0
	vmovsd	%xmm0,0(%r14)
	vmovsd	\src+8(%rbx),%xmm0
	vmovsd	%xmm0,8(%r14)
	vmovsd	\src+16(%rbx),%xmm0
	vmovsd	%xmm0,16(%r14)
	vmovsd	\src+24(%rbx),%xmm0
	vmovsd	%xmm0,24(%r14)
	vmovsd	\src+32(%rbx),%xmm0
	vmovsd	%xmm0,32(%r14)
	.endm

	.text
	.globl	ni_faceflux
	.type	ni_faceflux,@function
ni_faceflux:
	pushq	%rbp
	movq	%rsp,%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$FRAMESZ,%rsp
	andq	$-32,%rsp
	movq	%rsp,%rbx			/* 32-byte aligned frame base */

	movq	%rdi,OFF_N(%rbx)
	movq	%rsi,OFF_Q(%rbx)
	movq	%rdx,OFF_SHOCK(%rbx)
	movq	%rcx,OFF_HYB(%rbx)
	movq	%r8,OFF_FLUX(%rbx)
	vmovsd	%xmm0,OFF_TINY(%rbx)
	vmovsd	%xmm1,OFF_SDENS(%rbx)
	vmovsd	%xmm2,OFF_SPRES(%rbx)
	vmovsd	%xmm3,OFF_CVISC(%rbx)

	movq	$-1,OFF_C(%rbx)

/* ======================= loop over cells c = -1 .. n ====================== */
.Lcell_loop:
	movq	OFF_C(%rbx),%r12
	movq	%r12,%rax
	addq	$3,%rax
	imulq	$56,%rax,%rax
	addq	OFF_Q(%rbx),%rax
	movq	%rax,%r13			/* &q[7*(c+3)] */

/* ------------------------- step 1 : flattening -------------------------- */
	vmovapd	.LCabs(%rip),%xmm15
	vmovsd	-80(%r13),%xmm8			/* p(c-2) */
	vmovsd	-24(%r13),%xmm9			/* p(c-1) */
	vmovsd	32(%r13),%xmm10			/* p(c)   */
	vmovsd	88(%r13),%xmm11			/* p(c+1) */
	vmovsd	144(%r13),%xmm12		/* p(c+2) */

	vsubsd	%xmm9,%xmm11,%xmm0
	vandpd	%xmm15,%xmm0,%xmm0		/* d = |p(c+1)-p(c-1)| */
	vsubsd	%xmm8,%xmm12,%xmm1
	vandpd	%xmm15,%xmm1,%xmm1
	vmaxsd	.LCe99(%rip),%xmm1,%xmm1
	vdivsd	%xmm1,%xmm0,%xmm2		/* b */
	vmulsd	40(%r13),%xmm10,%xmm3		/* gamma(c) p(c) */
	vdivsd	%xmm3,%xmm0,%xmm3		/* z */

	vmovsd	.LC1(%rip),%xmm7		/* default coefficient 1 */
	vmovsd	64(%r13),%xmm4			/* u(c+1) */
	vmovsd	8(%r13),%xmm5			/* u(c)   */
	vcomisd	%xmm5,%xmm4
	jae	.Lflat_done
	vmovsd	.LC085(%rip),%xmm0
	vsubsd	%xmm2,%xmm0,%xmm0
	vdivsd	.LC010(%rip),%xmm0,%xmm0
	vmaxsd	.LC0(%rip),%xmm0,%xmm0
	vminsd	.LC1(%rip),%xmm0,%xmm0		/* clamp((0.85-b)/0.10,0,1) */
	vmovsd	.LC075(%rip),%xmm1
	vsubsd	%xmm3,%xmm1,%xmm1
	vdivsd	.LC050(%rip),%xmm1,%xmm1
	vminsd	.LC1(%rip),%xmm1,%xmm1		/* min((0.75-z)/0.50,1) */
	vmaxsd	%xmm1,%xmm0,%xmm7
	vminsd	.LC1(%rip),%xmm7,%xmm7
.Lflat_done:
	vmovsd	%xmm7,OFF_FLAT(%rbx)

/* --------------------- step 2 : WENO-Z reconstruction -------------------- */
	xorl	%r14d,%r14d			/* v = 0..6 */
.Lvar_loop:
	leaq	(%r13,%r14,8),%r15
	vmovsd	-112(%r15),%xmm0		/* s0 */
	vmovsd	-56(%r15),%xmm1			/* s1 */
	vmovsd	(%r15),%xmm2			/* s2 */
	vmovsd	56(%r15),%xmm3			/* s3 */
	vmovsd	112(%r15),%xmm4			/* s4 */
	vmovsd	.LC2(%rip),%xmm14

	/* b1 = 13/12 (s0-2s1+s2)^2 + 1/4 (s0-4s1+3s2)^2 */
	vmovapd	%xmm0,%xmm5
	vfnmadd231sd	%xmm14,%xmm1,%xmm5
	vaddsd	%xmm2,%xmm5,%xmm5
	vmulsd	%xmm5,%xmm5,%xmm5
	vmulsd	.LC1312(%rip),%xmm5,%xmm5
	vmovapd	%xmm0,%xmm6
	vfnmadd231sd	.LC4(%rip),%xmm1,%xmm6
	vfmadd231sd	.LC3(%rip),%xmm2,%xmm6
	vmulsd	%xmm6,%xmm6,%xmm6
	vfmadd231sd	.LC025(%rip),%xmm6,%xmm5
	vmovapd	%xmm5,%xmm8			/* b1 */

	/* b2 = 13/12 (s1-2s2+s3)^2 + 1/4 (s1-s3)^2 */
	vmovapd	%xmm1,%xmm5
	vfnmadd231sd	%xmm14,%xmm2,%xmm5
	vaddsd	%xmm3,%xmm5,%xmm5
	vmulsd	%xmm5,%xmm5,%xmm5
	vmulsd	.LC1312(%rip),%xmm5,%xmm5
	vsubsd	%xmm3,%xmm1,%xmm6
	vmulsd	%xmm6,%xmm6,%xmm6
	vfmadd231sd	.LC025(%rip),%xmm6,%xmm5
	vmovapd	%xmm5,%xmm9			/* b2 */

	/* b3 = 13/12 (s2-2s3+s4)^2 + 1/4 (3s2-4s3+s4)^2 */
	vmovapd	%xmm2,%xmm5
	vfnmadd231sd	%xmm14,%xmm3,%xmm5
	vaddsd	%xmm4,%xmm5,%xmm5
	vmulsd	%xmm5,%xmm5,%xmm5
	vmulsd	.LC1312(%rip),%xmm5,%xmm5
	vmulsd	.LC3(%rip),%xmm2,%xmm6
	vfnmadd231sd	.LC4(%rip),%xmm3,%xmm6
	vaddsd	%xmm4,%xmm6,%xmm6
	vmulsd	%xmm6,%xmm6,%xmm6
	vfmadd231sd	.LC025(%rip),%xmm6,%xmm5
	vmovapd	%xmm5,%xmm10			/* b3 */

	/* tau = |b1-b3| ; ck = 1 + tau/(bk+1e-36) */
	vsubsd	%xmm10,%xmm8,%xmm11
	vandpd	.LCabs(%rip),%xmm11,%xmm11
	vmovsd	.LCe36(%rip),%xmm12
	vmovsd	.LC1(%rip),%xmm13
	vaddsd	%xmm12,%xmm8,%xmm8
	vdivsd	%xmm8,%xmm11,%xmm8
	vaddsd	%xmm13,%xmm8,%xmm8		/* c1 */
	vaddsd	%xmm12,%xmm9,%xmm9
	vdivsd	%xmm9,%xmm11,%xmm9
	vaddsd	%xmm13,%xmm9,%xmm9		/* c2 */
	vaddsd	%xmm12,%xmm10,%xmm10
	vdivsd	%xmm10,%xmm11,%xmm10
	vaddsd	%xmm13,%xmm10,%xmm10		/* c3 */

	/* right-face value */
	vmovsd	.LC6i(%rip),%xmm15
	vmulsd	%xmm14,%xmm0,%xmm5
	vfnmadd231sd	.LC7(%rip),%xmm1,%xmm5
	vfmadd231sd	.LC11(%rip),%xmm2,%xmm5
	vmulsd	%xmm15,%xmm5,%xmm5		/* (2s0-7s1+11s2)/6 */
	vmulsd	.LC5(%rip),%xmm2,%xmm6
	vsubsd	%xmm1,%xmm6,%xmm6
	vfmadd231sd	%xmm14,%xmm3,%xmm6
	vmulsd	%xmm15,%xmm6,%xmm6		/* (-s1+5s2+2s3)/6 */
	vmulsd	%xmm14,%xmm2,%xmm7
	vfmadd231sd	.LC5(%rip),%xmm3,%xmm7
	vsubsd	%xmm4,%xmm7,%xmm7
	vmulsd	%xmm15,%xmm7,%xmm7		/* (2s2+5s3-s4)/6 */

	vmulsd	.LCw1(%rip),%xmm8,%xmm11
	vmulsd	.LCw6(%rip),%xmm9,%xmm12
	vmulsd	.LCw3(%rip),%xmm10,%xmm13
	vmulsd	%xmm11,%xmm5,%xmm5
	vfmadd231sd	%xmm12,%xmm6,%xmm5
	vfmadd231sd	%xmm13,%xmm7,%xmm5
	vaddsd	%xmm12,%xmm11,%xmm6
	vaddsd	%xmm13,%xmm6,%xmm6
	vdivsd	%xmm6,%xmm5,%xmm5
	vmovsd	%xmm5,OFF_T6(%rbx)		/* raw right value */

	/* left-face value */
	vmulsd	.LC5(%rip),%xmm1,%xmm5
	vsubsd	%xmm0,%xmm5,%xmm5
	vfmadd231sd	%xmm14,%xmm2,%xmm5
	vmulsd	%xmm15,%xmm5,%xmm5		/* (-s0+5s1+2s2)/6 */
	vmulsd	%xmm14,%xmm1,%xmm6
	vfmadd231sd	.LC5(%rip),%xmm2,%xmm6
	vsubsd	%xmm3,%xmm6,%xmm6
	vmulsd	%xmm15,%xmm6,%xmm6		/* (2s1+5s2-s3)/6 */
	vmulsd	.LC11(%rip),%xmm2,%xmm7
	vfnmadd231sd	.LC7(%rip),%xmm3,%xmm7
	vfmadd231sd	%xmm14,%xmm4,%xmm7
	vmulsd	%xmm15,%xmm7,%xmm7		/* (11s2-7s3+2s4)/6 */

	vmulsd	.LCw3(%rip),%xmm8,%xmm11
	vmulsd	.LCw6(%rip),%xmm9,%xmm12
	vmulsd	.LCw1(%rip),%xmm10,%xmm13
	vmulsd	%xmm11,%xmm5,%xmm5
	vfmadd231sd	%xmm12,%xmm6,%xmm5
	vfmadd231sd	%xmm13,%xmm7,%xmm5
	vaddsd	%xmm12,%xmm11,%xmm6
	vaddsd	%xmm13,%xmm6,%xmm6
	vdivsd	%xmm6,%xmm5,%xmm5		/* raw left value */

	/* mix with cell value using the flattening coefficient */
	vmovsd	OFF_FLAT(%rbx),%xmm13
	vmovsd	.LC1(%rip),%xmm12
	vsubsd	%xmm13,%xmm12,%xmm12		/* 1 - f */
	vmulsd	%xmm13,%xmm5,%xmm0
	vfmadd231sd	%xmm12,%xmm2,%xmm0	/* left  */
	vmovsd	OFF_T6(%rbx),%xmm1
	vmulsd	%xmm13,%xmm1,%xmm1
	vfmadd231sd	%xmm12,%xmm2,%xmm1	/* right */

	/* monotonicity: (right-s2)(s2-left) <= 0  ->  both = s2 */
	vsubsd	%xmm2,%xmm1,%xmm5
	vsubsd	%xmm0,%xmm2,%xmm6
	vmulsd	%xmm6,%xmm5,%xmm5
	vxorpd	%xmm7,%xmm7,%xmm7
	vcomisd	%xmm7,%xmm5
	ja	.Lmono_ok
	vmovapd	%xmm2,%xmm0
	vmovapd	%xmm2,%xmm1
.Lmono_ok:
	vmovsd	%xmm0,OFF_CURL(%rbx,%r14,8)
	vmovsd	%xmm1,OFF_CURR(%rbx,%r14,8)

	incq	%r14
	cmpq	$7,%r14
	jb	.Lvar_loop

	/* density and pressure floors on both face states */
	vmovsd	OFF_SDENS(%rbx),%xmm0
	vmovsd	OFF_SPRES(%rbx),%xmm1
	vmaxsd	OFF_CURL+0(%rbx),%xmm0,%xmm2
	vmovsd	%xmm2,OFF_CURL+0(%rbx)
	vmaxsd	OFF_CURR+0(%rbx),%xmm0,%xmm2
	vmovsd	%xmm2,OFF_CURR+0(%rbx)
	vmaxsd	OFF_CURL+32(%rbx),%xmm1,%xmm2
	vmovsd	%xmm2,OFF_CURL+32(%rbx)
	vmaxsd	OFF_CURR+32(%rbx),%xmm1,%xmm2
	vmovsd	%xmm2,OFF_CURR+32(%rbx)

/* ------------------- steps 3 and 4 : face c (only if c >= 0) ------------- */
	movq	OFF_C(%rbx),%r12
	testq	%r12,%r12
	js	.Lno_face

	leaq	(%r12,%r12,4),%r14
	shlq	$3,%r14
	addq	OFF_FLUX(%rbx),%r14		/* &flux[5*c] */

	leaq	OFF_PREVR(%rbx),%r15		/* left  state (cell c-1, right) */
	leaq	OFF_CURL(%rbx),%r13		/* right state (cell c,   left)  */

	vmovsd	0(%r15),%xmm0
	vminsd	0(%r13),%xmm0,%xmm0
	vminsd	32(%r15),%xmm0,%xmm0
	vminsd	32(%r13),%xmm0,%xmm0
	vcomisd	OFF_TINY(%rbx),%xmm0
	jae	.Lriemann

	vxorpd	%xmm0,%xmm0,%xmm0
	vmovsd	%xmm0,0(%r14)
	vmovsd	%xmm0,8(%r14)
	vmovsd	%xmm0,16(%r14)
	vmovsd	%xmm0,24(%r14)
	vmovsd	%xmm0,32(%r14)
	jmp	.Lviscosity

.Lriemann:
	STATEPREP %r15, OFF_UL, OFF_FL, OFF_CSL
	STATEPREP %r13, OFF_UR, OFF_FR, OFF_CSR

	/* Davis estimates: SL = min(uL-aL,uR-aR), SR = max(uL+aL,uR+aR) */
	vmovsd	8(%r15),%xmm0
	vmovsd	8(%r13),%xmm1
	vmovsd	OFF_CSL(%rbx),%xmm2
	vmovsd	OFF_CSR(%rbx),%xmm3
	vsubsd	%xmm2,%xmm0,%xmm4
	vsubsd	%xmm3,%xmm1,%xmm5
	vminsd	%xmm5,%xmm4,%xmm4
	vmovsd	%xmm4,OFF_SL(%rbx)
	vaddsd	%xmm2,%xmm0,%xmm6
	vaddsd	%xmm3,%xmm1,%xmm7
	vmaxsd	%xmm7,%xmm6,%xmm6
	vmovsd	%xmm6,OFF_SR(%rbx)

	/* pick HLL (hybrid and a shock flag set) or HLLC */
	movq	OFF_HYB(%rbx),%rax
	testq	%rax,%rax
	je	.Lhllc
	movq	OFF_SHOCK(%rbx),%rax
	movq	OFF_C(%rbx),%rcx
	movq	(%rax,%rcx,8),%r9		/* flag of cell c-1 */
	orq	8(%rax,%rcx,8),%r9		/* flag of cell c   */
	testq	%r9,%r9
	jne	.Lhll

/* ------------------------------ HLLC branch ----------------------------- */
.Lhllc:
	vmovsd	OFF_SL(%rbx),%xmm4
	vxorpd	%xmm0,%xmm0,%xmm0
	vcomisd	%xmm0,%xmm4			/* SL >= 0 ? */
	jb	.Lhllc_1
	COPY5	OFF_FL
	jmp	.Lviscosity
.Lhllc_1:
	vmovsd	OFF_SR(%rbx),%xmm6
	vxorpd	%xmm0,%xmm0,%xmm0
	vcomisd	%xmm6,%xmm0			/* 0 > SR  <=>  SR < 0 */
	jbe	.Lhllc_star
	COPY5	OFF_FR
	jmp	.Lviscosity

.Lhllc_star:
	vmovsd	OFF_SL(%rbx),%xmm4
	vmovsd	OFF_SR(%rbx),%xmm6
	vmovsd	0(%r15),%xmm8			/* rhoL */
	vmovsd	8(%r15),%xmm9			/* uL   */
	vmovsd	32(%r15),%xmm10			/* pL   */
	vmovsd	0(%r13),%xmm11			/* rhoR */
	vmovsd	8(%r13),%xmm12			/* uR   */
	vmovsd	32(%r13),%xmm13			/* pR   */
	vsubsd	%xmm9,%xmm4,%xmm0
	vmulsd	%xmm8,%xmm0,%xmm0		/* mL = rhoL (SL-uL) */
	vsubsd	%xmm12,%xmm6,%xmm1
	vmulsd	%xmm11,%xmm1,%xmm1		/* mR = rhoR (SR-uR) */
	vmulsd	%xmm12,%xmm1,%xmm2
	vfnmadd231sd	%xmm9,%xmm0,%xmm2
	vaddsd	%xmm10,%xmm2,%xmm2
	vsubsd	%xmm13,%xmm2,%xmm2
	vsubsd	%xmm0,%xmm1,%xmm3
	vdivsd	%xmm3,%xmm2,%xmm2		/* qs */
	vmovsd	%xmm2,OFF_QS(%rbx)
	vsubsd	%xmm9,%xmm2,%xmm3
	vmulsd	%xmm0,%xmm3,%xmm3
	vaddsd	%xmm10,%xmm3,%xmm3		/* ps */
	vmovsd	%xmm3,OFF_PS(%rbx)

	vxorpd	%xmm0,%xmm0,%xmm0
	vcomisd	%xmm0,%xmm2			/* qs >= 0 ? */
	jb	.Lstar_right
	movq	%r15,%r9
	vmovsd	OFF_SL(%rbx),%xmm15
	leaq	OFF_UL(%rbx),%r10
	leaq	OFF_FL(%rbx),%r11
	jmp	.Lstar_common
.Lstar_right:
	movq	%r13,%r9
	vmovsd	OFF_SR(%rbx),%xmm15
	leaq	OFF_UR(%rbx),%r10
	leaq	OFF_FR(%rbx),%r11

.Lstar_common:
	vmovsd	OFF_QS(%rbx),%xmm2
	vmovsd	OFF_PS(%rbx),%xmm3
	vmovsd	0(%r9),%xmm4			/* rho */
	vmovsd	8(%r9),%xmm5			/* u   */
	vmovsd	16(%r9),%xmm6			/* v   */
	vmovsd	24(%r9),%xmm7			/* w   */
	vmovsd	32(%r9),%xmm8			/* p   */
	vsubsd	%xmm5,%xmm15,%xmm9		/* k = S - u  */
	vsubsd	%xmm2,%xmm15,%xmm10		/* d = S - qs */
	vmulsd	%xmm9,%xmm4,%xmm11
	vdivsd	%xmm10,%xmm11,%xmm11		/* rho* */

	vsubsd	0(%r10),%xmm11,%xmm0
	vmulsd	%xmm15,%xmm0,%xmm0
	vaddsd	0(%r11),%xmm0,%xmm0
	vmovsd	%xmm0,0(%r14)

	vmulsd	%xmm2,%xmm11,%xmm0
	vsubsd	8(%r10),%xmm0,%xmm0
	vmulsd	%xmm15,%xmm0,%xmm0
	vaddsd	8(%r11),%xmm0,%xmm0
	vmovsd	%xmm0,8(%r14)

	vmulsd	%xmm6,%xmm11,%xmm0
	vsubsd	16(%r10),%xmm0,%xmm0
	vmulsd	%xmm15,%xmm0,%xmm0
	vaddsd	16(%r11),%xmm0,%xmm0
	vmovsd	%xmm0,16(%r14)

	vmulsd	%xmm7,%xmm11,%xmm0
	vsubsd	24(%r10),%xmm0,%xmm0
	vmulsd	%xmm15,%xmm0,%xmm0
	vaddsd	24(%r11),%xmm0,%xmm0
	vmovsd	%xmm0,24(%r14)

	vmovsd	32(%r10),%xmm12			/* E */
	vmulsd	%xmm9,%xmm12,%xmm0		/* E k */
	vfmadd231sd	%xmm2,%xmm3,%xmm0	/* + ps qs */
	vfnmadd231sd	%xmm5,%xmm8,%xmm0	/* - p u   */
	vdivsd	%xmm10,%xmm0,%xmm0		/* E*      */
	vsubsd	%xmm12,%xmm0,%xmm0
	vmulsd	%xmm15,%xmm0,%xmm0
	vaddsd	32(%r11),%xmm0,%xmm0
	vmovsd	%xmm0,32(%r14)
	jmp	.Lviscosity

/* ------------------------------- HLL branch ----------------------------- */
.Lhll:
	vmovsd	OFF_SL(%rbx),%xmm4
	vxorpd	%xmm0,%xmm0,%xmm0
	vcomisd	%xmm0,%xmm4			/* SL > 0 ? */
	jbe	.Lhll_1
	COPY5	OFF_FL
	jmp	.Lviscosity
.Lhll_1:
	vmovsd	OFF_SR(%rbx),%xmm6
	vxorpd	%xmm0,%xmm0,%xmm0
	vcomisd	%xmm6,%xmm0			/* SR < 0 ? */
	jbe	.Lhll_mid
	COPY5	OFF_FR
	jmp	.Lviscosity
.Lhll_mid:
	vmovsd	OFF_SL(%rbx),%xmm4
	vmovsd	OFF_SR(%rbx),%xmm6
	vsubsd	%xmm4,%xmm6,%xmm7		/* SR - SL */
	vmulsd	%xmm4,%xmm6,%xmm8		/* SR SL   */
	xorl	%ecx,%ecx
.Lhll_loop:
	vmovsd	OFF_FL(%rbx,%rcx,8),%xmm0
	vmulsd	%xmm6,%xmm0,%xmm0
	vmovsd	OFF_FR(%rbx,%rcx,8),%xmm1
	vfnmadd231sd	%xmm4,%xmm1,%xmm0
	vmovsd	OFF_UR(%rbx,%rcx,8),%xmm2
	vsubsd	OFF_UL(%rbx,%rcx,8),%xmm2,%xmm2
	vfmadd231sd	%xmm8,%xmm2,%xmm0
	vdivsd	%xmm7,%xmm0,%xmm0
	vmovsd	%xmm0,(%r14,%rcx,8)
	incq	%rcx
	cmpq	$5,%rcx
	jb	.Lhll_loop

/* --------------------------- step 4 : viscosity -------------------------- */
.Lviscosity:
	vmovsd	OFF_CVISC(%rbx),%xmm15
	vxorpd	%xmm0,%xmm0,%xmm0
	vucomisd	%xmm0,%xmm15
	jp	.Lvisc_do
	je	.Lno_face
.Lvisc_do:
	movq	OFF_C(%rbx),%rcx
	movq	%rcx,%rax
	addq	$3,%rax
	imulq	$56,%rax,%rax
	addq	OFF_Q(%rbx),%rax
	movq	%rax,%r10			/* cell c   = B */
	leaq	-56(%rax),%r9			/* cell c-1 = A */

	vmovsd	8(%r9),%xmm0			/* uA */
	vmovsd	8(%r10),%xmm1			/* uB */
	vsubsd	%xmm1,%xmm0,%xmm2
	vxorpd	%xmm3,%xmm3,%xmm3
	vmaxsd	%xmm3,%xmm2,%xmm2
	vmulsd	%xmm15,%xmm2,%xmm15		/* nu = cvisc max(uA-uB,0) */

	vmovsd	0(%r9),%xmm4			/* rhoA */
	vmovsd	16(%r9),%xmm5			/* vA   */
	vmovsd	24(%r9),%xmm6			/* wA   */
	vmovsd	48(%r9),%xmm7			/* eintA */
	vmulsd	%xmm0,%xmm0,%xmm8
	vfmadd231sd	%xmm5,%xmm5,%xmm8
	vfmadd231sd	%xmm6,%xmm6,%xmm8
	vmulsd	.LChalf(%rip),%xmm8,%xmm8
	vmulsd	%xmm4,%xmm8,%xmm8
	vaddsd	%xmm7,%xmm8,%xmm8		/* EA */
	vmulsd	%xmm4,%xmm0,%xmm9		/* rhoA uA */
	vmulsd	%xmm4,%xmm5,%xmm10		/* rhoA vA */
	vmulsd	%xmm4,%xmm6,%xmm11		/* rhoA wA */

	vmovsd	0(%r10),%xmm12			/* rhoB */
	vmovsd	16(%r10),%xmm13			/* vB   */
	vmovsd	24(%r10),%xmm14			/* wB   */
	vmulsd	%xmm1,%xmm1,%xmm2
	vfmadd231sd	%xmm13,%xmm13,%xmm2
	vfmadd231sd	%xmm14,%xmm14,%xmm2
	vmulsd	.LChalf(%rip),%xmm2,%xmm2
	vmulsd	%xmm12,%xmm2,%xmm2
	vaddsd	48(%r10),%xmm2,%xmm2		/* EB */

	vsubsd	%xmm12,%xmm4,%xmm3
	vmulsd	%xmm15,%xmm3,%xmm3
	vaddsd	0(%r14),%xmm3,%xmm3
	vmovsd	%xmm3,0(%r14)

	vmulsd	%xmm12,%xmm1,%xmm3
	vsubsd	%xmm3,%xmm9,%xmm3
	vmulsd	%xmm15,%xmm3,%xmm3
	vaddsd	8(%r14),%xmm3,%xmm3
	vmovsd	%xmm3,8(%r14)

	vmulsd	%xmm12,%xmm13,%xmm3
	vsubsd	%xmm3,%xmm10,%xmm3
	vmulsd	%xmm15,%xmm3,%xmm3
	vaddsd	16(%r14),%xmm3,%xmm3
	vmovsd	%xmm3,16(%r14)

	vmulsd	%xmm12,%xmm14,%xmm3
	vsubsd	%xmm3,%xmm11,%xmm3
	vmulsd	%xmm15,%xmm3,%xmm3
	vaddsd	24(%r14),%xmm3,%xmm3
	vmovsd	%xmm3,24(%r14)

	vsubsd	%xmm2,%xmm8,%xmm3
	vmulsd	%xmm15,%xmm3,%xmm3
	vaddsd	32(%r14),%xmm3,%xmm3
	vmovsd	%xmm3,32(%r14)

/* ---------------- shift this cell's right state to "previous" ----------- */
.Lno_face:
	vmovupd	OFF_CURR+0(%rbx),%ymm0
	vmovupd	%ymm0,OFF_PREVR+0(%rbx)
	vmovupd	OFF_CURR+32(%rbx),%ymm0
	vmovupd	%ymm0,OFF_PREVR+32(%rbx)

	movq	OFF_C(%rbx),%rax
	incq	%rax
	movq	%rax,OFF_C(%rbx)
	cmpq	OFF_N(%rbx),%rax
	jle	.Lcell_loop

	vzeroupper
	leaq	-40(%rbp),%rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	ni_faceflux,.-ni_faceflux
	.section	.note.GNU-stack,"",@progbits
