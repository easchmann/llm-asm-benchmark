/* spark_faceflux: WENO-Z reconstruction + HLL/HLLC Riemann solver + artificial viscosity
 *
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres, double cvisc,
 *                     double *flux)
 *
 * SysV AMD64, SSE2 only.  call-id: 687737
 *
 * Fix vs. previous version: the stack frame slots started at -64(%rbp) and the
 * 7-double L-state buffer spanned -64..-8(%rbp), which overlapped the registers
 * pushed right after %rbp (%rbx at -8, %r12 at -16, %r13 at -24, %r14 at -32,
 * %r15 at -40).  Copying a face state therefore destroyed the saved callee-saved
 * registers.  All frame slots now start at -128(%rbp), far below the save area.
 */

	.section .rodata
	.align 16
absmask:	.quad 0x7fffffffffffffff
		.quad 0x7fffffffffffffff
	.align 8
one:	.double 1.0
zerod:	.double 0.0
half:	.double 0.5
c025:	.double 0.25
c085:	.double 0.85
c075:	.double 0.75
/* exactly the double value of (0.85 - 0.75) */
cden:	.quad 0x3FB9999999999998
c1e99:	.double 1e-99
c1e36:	.double 1e-36
c3d:	.double 3.0
c4d:	.double 4.0
c5d:	.double 5.0
c6d:	.double 6.0
c7d:	.double 7.0
c11d:	.double 11.0
c12d:	.double 12.0
c13d:	.double 13.0
d01:	.double 0.1
d03:	.double 0.3
d06:	.double 0.6

	.text

/* ---------------- stack frame layout (offsets from %rbp) ----------------
 * -8 .. -40 : pushed %rbx, %r12, %r13, %r14, %r15  (do NOT touch)
 * everything below starts at -128 so there is no overlap at all.
 */
	.equ	LS,    -128	/* L state  = right[f-1], 7 doubles  (-128..-72) */
	.equ	RS,    -192	/* R state  = left[f],    7 doubles  (-192..-136) */
	.equ	RB,    -256	/* right[f],              7 doubles  (-256..-200) */
	.equ	FLB,   -320	/* F_L, 5 doubles */
	.equ	FRB,   -384	/* F_R, 5 doubles */
	.equ	ULB,   -448	/* U_L, 5 doubles */
	.equ	URB,   -512	/* U_R, 5 doubles */
	.equ	FBB,   -576	/* F,   5 doubles */
	.equ	USB,   -640	/* U*,  5 doubles */
	.equ	FLATO, -648
	.equ	SDO,   -656	/* smalldens */
	.equ	SPO,   -664	/* smallpres */
	.equ	TINYO, -672
	.equ	CVO,   -680	/* cvisc     */
	.equ	C1312, -688	/* 13.0/12.0 */
	.equ	SLO,   -696
	.equ	SRO,   -704
	.equ	QSO,   -712
	.equ	PSO,   -720
	.equ	SSO,   -728
	.equ	DDO,   -736
	.equ	T1O,   -744
	.equ	HYBO,  -752

/* E, U, F of a state:  A1 = state base, A2 = U base, A3 = F base */
.macro	STATEFLUX A1,A2,A3
	movsd	\A1+8(%rbp),%xmm2		/* u   */
	movapd	%xmm2,%xmm0
	mulsd	%xmm0,%xmm0
	movsd	\A1+16(%rbp),%xmm1
	mulsd	%xmm1,%xmm1
	addsd	%xmm1,%xmm0
	movsd	\A1+24(%rbp),%xmm1
	mulsd	%xmm1,%xmm1
	addsd	%xmm1,%xmm0			/* u^2+v^2+w^2 */
	movsd	\A1+0(%rbp),%xmm1		/* rho */
	movapd	%xmm1,%xmm7
	mulsd	half(%rip),%xmm7
	mulsd	%xmm0,%xmm7
	addsd	\A1+48(%rbp),%xmm7		/* E   */
	movsd	%xmm7,\A2+32(%rbp)
	movsd	%xmm1,\A2+0(%rbp)
	movapd	%xmm1,%xmm3
	mulsd	%xmm2,%xmm3			/* rho*u */
	movsd	%xmm3,\A2+8(%rbp)
	movsd	%xmm3,\A3+0(%rbp)
	movapd	%xmm1,%xmm4
	mulsd	\A1+16(%rbp),%xmm4
	movsd	%xmm4,\A2+16(%rbp)
	movapd	%xmm1,%xmm5
	mulsd	\A1+24(%rbp),%xmm5
	movsd	%xmm5,\A2+24(%rbp)
	movapd	%xmm3,%xmm6
	mulsd	%xmm2,%xmm6
	addsd	\A1+32(%rbp),%xmm6
	movsd	%xmm6,\A3+8(%rbp)
	movapd	%xmm3,%xmm6
	mulsd	\A1+16(%rbp),%xmm6
	movsd	%xmm6,\A3+16(%rbp)
	movapd	%xmm3,%xmm6
	mulsd	\A1+24(%rbp),%xmm6
	movsd	%xmm6,\A3+24(%rbp)
	movapd	%xmm7,%xmm6
	addsd	\A1+32(%rbp),%xmm6
	mulsd	%xmm2,%xmm6
	movsd	%xmm6,\A3+32(%rbp)
.endm

	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	pushq	%rbp
	movq	%rsp,%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$1024,%rsp			/* lowest slot used: -752(%rbp) */
	andq	$-16,%rsp			/* keep %rsp 16-byte aligned     */

	movq	%rdi,%r14			/* n            */
	leaq	224(%rsi),%rbx			/* qb = q + 224 (cell 0)         */
	movq	%rdx,%r15			/* shock        */
	movq	%rcx,HYBO(%rbp)			/* hybrid       */
	movq	%r8,%r13			/* flux         */
	movsd	%xmm0,TINYO(%rbp)
	movsd	%xmm1,SDO(%rbp)
	movsd	%xmm2,SPO(%rbp)
	movsd	%xmm3,CVO(%rbp)
	movsd	c13d(%rip),%xmm4
	divsd	c12d(%rip),%xmm4
	movsd	%xmm4,C1312(%rbp)

/* ---- prime: cell -1, keep its right state as L of face 0 ---- */
	movq	$-1,%r12
	call	.Lcellstate
	xorl	%eax,%eax
.Lprimecp:
	movsd	RB(%rbp,%rax),%xmm0
	movsd	%xmm0,LS(%rbp,%rax)
	addq	$8,%rax
	cmpq	$56,%rax
	jne	.Lprimecp

	xorq	%r12,%r12			/* f = 0 */

/* ======================= main face loop ======================= */
.Lmainloop:
	call	.Lcellstate			/* -> FLAT, RS(left[f]), RB(right[f]) */

/* ---------------- step 3: Riemann flux ---------------- */
	xorpd	%xmm6,%xmm6
	movsd	TINYO(%rbp),%xmm7
	movsd	LS+0(%rbp),%xmm0
	comisd	%xmm6,%xmm0
	jbe	.LtkA
	comisd	%xmm7,%xmm0
	jb	.Lzeroflux
.LtkA:
	movsd	LS+32(%rbp),%xmm0
	comisd	%xmm6,%xmm0
	jbe	.LtkB
	comisd	%xmm7,%xmm0
	jb	.Lzeroflux
.LtkB:
	movsd	RS+0(%rbp),%xmm0
	comisd	%xmm6,%xmm0
	jbe	.LtkC
	comisd	%xmm7,%xmm0
	jb	.Lzeroflux
.LtkC:
	movsd	RS+32(%rbp),%xmm0
	comisd	%xmm6,%xmm0
	jbe	.LtkD
	comisd	%xmm7,%xmm0
	jb	.Lzeroflux
.LtkD:
	/* sound speeds, SL, SR */
	movsd	LS+40(%rbp),%xmm0
	mulsd	LS+32(%rbp),%xmm0
	divsd	LS+0(%rbp),%xmm0
	sqrtsd	%xmm0,%xmm0			/* cL */
	movsd	LS+8(%rbp),%xmm1
	movapd	%xmm1,%xmm2
	subsd	%xmm0,%xmm2			/* uL-cL */
	addsd	%xmm1,%xmm0			/* uL+cL */
	movsd	RS+40(%rbp),%xmm3
	mulsd	RS+32(%rbp),%xmm3
	divsd	RS+0(%rbp),%xmm3
	sqrtsd	%xmm3,%xmm3			/* cR */
	movsd	RS+8(%rbp),%xmm1
	movapd	%xmm1,%xmm4
	subsd	%xmm3,%xmm4			/* uR-cR */
	addsd	%xmm1,%xmm3			/* uR+cR */
	minsd	%xmm4,%xmm2
	movsd	%xmm2,SLO(%rbp)
	maxsd	%xmm3,%xmm0
	movsd	%xmm0,SRO(%rbp)

	STATEFLUX LS,ULB,FLB
	STATEFLUX RS,URB,FRB

	/* hybrid / shock test */
	movq	HYBO(%rbp),%rax
	testq	%rax,%rax
	jz	.Lnohyb
	movq	%r12,%rax
	movq	(%r15,%rax,8),%rcx		/* shock of cell f-1 */
	orq	8(%r15,%rax,8),%rcx		/* shock of cell f   */
	jz	.Lnohyb

	/* ---- HLL ---- */
	xorpd	%xmm1,%xmm1
	movsd	SLO(%rbp),%xmm0
	comisd	%xmm1,%xmm0
	ja	.LcopyFL
	movsd	SRO(%rbp),%xmm0
	comisd	%xmm1,%xmm0
	jb	.LcopyFR
	movsd	SRO(%rbp),%xmm2
	movsd	SLO(%rbp),%xmm3
	movapd	%xmm2,%xmm4
	mulsd	%xmm3,%xmm4			/* SR*SL  */
	movapd	%xmm2,%xmm5
	subsd	%xmm3,%xmm5			/* SR-SL  */
	xorq	%rdi,%rdi
.Lhllloop:
	movsd	FLB(%rbp,%rdi),%xmm0
	mulsd	%xmm2,%xmm0
	movsd	FRB(%rbp,%rdi),%xmm1
	mulsd	%xmm3,%xmm1
	subsd	%xmm1,%xmm0
	movsd	URB(%rbp,%rdi),%xmm1
	subsd	ULB(%rbp,%rdi),%xmm1
	mulsd	%xmm4,%xmm1
	addsd	%xmm1,%xmm0
	divsd	%xmm5,%xmm0
	movsd	%xmm0,FBB(%rbp,%rdi)
	addq	$8,%rdi
	cmpq	$40,%rdi
	jne	.Lhllloop
	jmp	.Lvisc

.Lnohyb:
	xorpd	%xmm1,%xmm1
	movsd	SLO(%rbp),%xmm0
	comisd	%xmm1,%xmm0
	jae	.LcopyFL

	/* ---- HLLC ---- */
	movsd	SRO(%rbp),%xmm0
	subsd	RS+8(%rbp),%xmm0		/* SR-uR */
	movsd	SLO(%rbp),%xmm1
	subsd	LS+8(%rbp),%xmm1		/* SL-uL */
	movsd	RS+0(%rbp),%xmm2
	mulsd	RS+8(%rbp),%xmm2
	mulsd	%xmm0,%xmm2
	movsd	LS+0(%rbp),%xmm3
	mulsd	LS+8(%rbp),%xmm3
	mulsd	%xmm1,%xmm3
	subsd	%xmm3,%xmm2
	addsd	LS+32(%rbp),%xmm2
	subsd	RS+32(%rbp),%xmm2		/* numerator */
	movsd	RS+0(%rbp),%xmm4
	mulsd	%xmm0,%xmm4
	movsd	LS+0(%rbp),%xmm5
	mulsd	%xmm1,%xmm5
	subsd	%xmm5,%xmm4			/* denominator */
	divsd	%xmm4,%xmm2			/* qs */
	movsd	%xmm2,QSO(%rbp)
	movsd	LS+0(%rbp),%xmm6
	mulsd	%xmm1,%xmm6
	movapd	%xmm2,%xmm7
	subsd	LS+8(%rbp),%xmm7
	mulsd	%xmm7,%xmm6
	addsd	LS+32(%rbp),%xmm6		/* ps */
	movsd	%xmm6,PSO(%rbp)

	xorpd	%xmm0,%xmm0
	comisd	%xmm0,%xmm2
	jae	.Lusel
	movsd	SRO(%rbp),%xmm1
	comisd	%xmm0,%xmm1
	jae	.Luser
	jmp	.LcopyFR
.Lusel:
	leaq	LS(%rbp),%rsi
	leaq	ULB(%rbp),%rdx
	leaq	FLB(%rbp),%rcx
	movsd	SLO(%rbp),%xmm0
	jmp	.Lhllc2
.Luser:
	leaq	RS(%rbp),%rsi
	leaq	URB(%rbp),%rdx
	leaq	FRB(%rbp),%rcx
	movsd	SRO(%rbp),%xmm0
.Lhllc2:
	movsd	%xmm0,SSO(%rbp)
	subsd	QSO(%rbp),%xmm0			/* d = S - qs */
	movsd	%xmm0,DDO(%rbp)
	movsd	SSO(%rbp),%xmm1
	subsd	8(%rsi),%xmm1			/* S - u_K */
	movsd	%xmm1,T1O(%rbp)
	movsd	(%rsi),%xmm2
	mulsd	%xmm1,%xmm2
	divsd	%xmm0,%xmm2			/* rho_K*(S-u_K)/d */
	movsd	%xmm2,USB+0(%rbp)
	movapd	%xmm2,%xmm3
	mulsd	QSO(%rbp),%xmm3
	movsd	%xmm3,USB+8(%rbp)
	movsd	(%rsi),%xmm3
	mulsd	16(%rsi),%xmm3
	mulsd	T1O(%rbp),%xmm3
	divsd	DDO(%rbp),%xmm3
	movsd	%xmm3,USB+16(%rbp)
	movsd	(%rsi),%xmm3
	mulsd	24(%rsi),%xmm3
	mulsd	T1O(%rbp),%xmm3
	divsd	DDO(%rbp),%xmm3
	movsd	%xmm3,USB+24(%rbp)
	movsd	32(%rdx),%xmm3			/* E_K */
	mulsd	T1O(%rbp),%xmm3
	divsd	DDO(%rbp),%xmm3
	movsd	PSO(%rbp),%xmm4
	mulsd	QSO(%rbp),%xmm4
	movsd	32(%rsi),%xmm5
	mulsd	8(%rsi),%xmm5
	subsd	%xmm5,%xmm4
	divsd	DDO(%rbp),%xmm4
	addsd	%xmm4,%xmm3
	movsd	%xmm3,USB+32(%rbp)
	movsd	SSO(%rbp),%xmm7
	xorq	%rdi,%rdi
.Lhllcloop:
	movsd	USB(%rbp,%rdi),%xmm0
	subsd	(%rdx,%rdi),%xmm0
	mulsd	%xmm7,%xmm0
	addsd	(%rcx,%rdi),%xmm0
	movsd	%xmm0,FBB(%rbp,%rdi)
	addq	$8,%rdi
	cmpq	$40,%rdi
	jne	.Lhllcloop
	jmp	.Lvisc

.LcopyFL:
	xorq	%rdi,%rdi
.LcFLl:
	movsd	FLB(%rbp,%rdi),%xmm0
	movsd	%xmm0,FBB(%rbp,%rdi)
	addq	$8,%rdi
	cmpq	$40,%rdi
	jne	.LcFLl
	jmp	.Lvisc
.LcopyFR:
	xorq	%rdi,%rdi
.LcFRl:
	movsd	FRB(%rbp,%rdi),%xmm0
	movsd	%xmm0,FBB(%rbp,%rdi)
	addq	$8,%rdi
	cmpq	$40,%rdi
	jne	.LcFRl
	jmp	.Lvisc
.Lzeroflux:
	xorpd	%xmm0,%xmm0
	movsd	%xmm0,FBB+0(%rbp)
	movsd	%xmm0,FBB+8(%rbp)
	movsd	%xmm0,FBB+16(%rbp)
	movsd	%xmm0,FBB+24(%rbp)
	movsd	%xmm0,FBB+32(%rbp)

/* ---------------- step 4: artificial viscosity + store ---------------- */
.Lvisc:
	imulq	$56,%r12,%rax
	addq	%rbx,%rax			/* &cell f   (B) */
	leaq	-56(%rax),%rdx			/* &cell f-1 (A) */
	movsd	8(%rdx),%xmm0
	subsd	8(%rax),%xmm0			/* -(uB-uA) */
	xorpd	%xmm1,%xmm1
	maxsd	%xmm1,%xmm0
	mulsd	CVO(%rbp),%xmm0			/* nu */
	movsd	(%rdx),%xmm2			/* rhoA */
	movsd	(%rax),%xmm3			/* rhoB */

	movapd	%xmm2,%xmm4
	subsd	%xmm3,%xmm4
	mulsd	%xmm0,%xmm4
	addsd	FBB+0(%rbp),%xmm4
	movsd	%xmm4,0(%r13)

	movapd	%xmm2,%xmm4
	mulsd	8(%rdx),%xmm4
	movapd	%xmm3,%xmm5
	mulsd	8(%rax),%xmm5
	subsd	%xmm5,%xmm4
	mulsd	%xmm0,%xmm4
	addsd	FBB+8(%rbp),%xmm4
	movsd	%xmm4,8(%r13)

	movapd	%xmm2,%xmm4
	mulsd	16(%rdx),%xmm4
	movapd	%xmm3,%xmm5
	mulsd	16(%rax),%xmm5
	subsd	%xmm5,%xmm4
	mulsd	%xmm0,%xmm4
	addsd	FBB+16(%rbp),%xmm4
	movsd	%xmm4,16(%r13)

	movapd	%xmm2,%xmm4
	mulsd	24(%rdx),%xmm4
	movapd	%xmm3,%xmm5
	mulsd	24(%rax),%xmm5
	subsd	%xmm5,%xmm4
	mulsd	%xmm0,%xmm4
	addsd	FBB+24(%rbp),%xmm4
	movsd	%xmm4,24(%r13)

	/* energy: rho*0.5*(u^2+v^2+w^2) + re */
	movsd	8(%rdx),%xmm4
	mulsd	%xmm4,%xmm4
	movsd	16(%rdx),%xmm5
	mulsd	%xmm5,%xmm5
	addsd	%xmm5,%xmm4
	movsd	24(%rdx),%xmm5
	mulsd	%xmm5,%xmm5
	addsd	%xmm5,%xmm4
	movapd	%xmm2,%xmm6
	mulsd	half(%rip),%xmm6
	mulsd	%xmm4,%xmm6
	addsd	48(%rdx),%xmm6			/* C_A[4] */
	movsd	8(%rax),%xmm4
	mulsd	%xmm4,%xmm4
	movsd	16(%rax),%xmm5
	mulsd	%xmm5,%xmm5
	addsd	%xmm5,%xmm4
	movsd	24(%rax),%xmm5
	mulsd	%xmm5,%xmm5
	addsd	%xmm5,%xmm4
	movapd	%xmm3,%xmm7
	mulsd	half(%rip),%xmm7
	mulsd	%xmm4,%xmm7
	addsd	48(%rax),%xmm7			/* C_B[4] */
	subsd	%xmm7,%xmm6
	mulsd	%xmm0,%xmm6
	addsd	FBB+32(%rbp),%xmm6
	movsd	%xmm6,32(%r13)

	/* right[f] becomes L of next face */
	xorl	%eax,%eax
.Lshift:
	movsd	RB(%rbp,%rax),%xmm0
	movsd	%xmm0,LS(%rbp,%rax)
	addq	$8,%rax
	cmpq	$56,%rax
	jne	.Lshift

	addq	$40,%r13
	incq	%r12
	cmpq	%r14,%r12
	jle	.Lmainloop

	leaq	-40(%rbp),%rsp			/* undo frame + alignment       */
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

/* ==================================================================
 * .Lcellstate : for cell c = %r12 compute
 *     FLATO(%rbp)    = flattening coefficient
 *     RS(%rbp)[0..6] = left[c]      RB(%rbp)[0..6] = right[c]
 * clobbers rax,rcx,rdx,rsi,rdi,r8,xmm0-xmm15 ; preserves rbx,r12-r15
 * ================================================================== */
.Lcellstate:
/* ---- step 1: flattening ---- */
	movsd	one(%rip),%xmm7			/* m = 1 */
	movq	%r12,%rcx
	decq	%rcx				/* j = c-1 */
	movl	$3,%r8d
.Lflatloop:
	imulq	$56,%rcx,%rax
	addq	%rbx,%rax			/* &cell j */
	movsd	88(%rax),%xmm0			/* p[j+1] */
	subsd	-24(%rax),%xmm0			/* p[j-1] */
	andpd	absmask(%rip),%xmm0		/* d1 */
	movsd	144(%rax),%xmm1			/* p[j+2] */
	subsd	-80(%rax),%xmm1			/* p[j-2] */
	andpd	absmask(%rip),%xmm1		/* d2 */
	maxsd	c1e99(%rip),%xmm1
	movapd	%xmm0,%xmm2
	divsd	%xmm1,%xmm2			/* beta */
	movsd	40(%rax),%xmm3			/* gamma[j] */
	mulsd	32(%rax),%xmm3			/* *p[j]    */
	divsd	%xmm3,%xmm0			/* z        */
	movsd	c085(%rip),%xmm4
	subsd	%xmm2,%xmm4
	divsd	cden(%rip),%xmm4
	minsd	one(%rip),%xmm4
	maxsd	zerod(%rip),%xmm4		/* g */
	movsd	64(%rax),%xmm5			/* u[j+1] */
	comisd	-48(%rax),%xmm5			/* u[j-1] */
	jb	.LfThen
	movsd	one(%rip),%xmm4
	jmp	.LfDone
.LfThen:
	movsd	c075(%rip),%xmm6
	subsd	%xmm0,%xmm6
	divsd	half(%rip),%xmm6
	minsd	one(%rip),%xmm6
	maxsd	%xmm6,%xmm4
.LfDone:
	minsd	%xmm4,%xmm7
	incq	%rcx
	decl	%r8d
	jnz	.Lflatloop
	movsd	%xmm7,FLATO(%rbp)

/* ---- step 2: WENO-Z face states ---- */
	imulq	$56,%r12,%rsi
	addq	%rbx,%rsi			/* &cell c */
	xorq	%rdi,%rdi
.Lvarloop:
	movsd	-112(%rsi,%rdi),%xmm8		/* s0 */
	movsd	-56(%rsi,%rdi),%xmm9		/* s1 */
	movsd	(%rsi,%rdi),%xmm10		/* s2 */
	movsd	56(%rsi,%rdi),%xmm11		/* s3 */
	movsd	112(%rsi,%rdi),%xmm12		/* s4 */

	/* b1 = 13/12*(s0-2s1+s2)^2 + 1/4*(s0-4s1+3s2)^2 */
	movapd	%xmm9,%xmm1
	addsd	%xmm1,%xmm1
	movapd	%xmm8,%xmm0
	subsd	%xmm1,%xmm0
	addsd	%xmm10,%xmm0
	mulsd	%xmm0,%xmm0
	mulsd	C1312(%rbp),%xmm0
	movapd	%xmm9,%xmm1
	mulsd	c4d(%rip),%xmm1
	movapd	%xmm8,%xmm2
	subsd	%xmm1,%xmm2
	movapd	%xmm10,%xmm3
	mulsd	c3d(%rip),%xmm3
	addsd	%xmm3,%xmm2
	mulsd	%xmm2,%xmm2
	mulsd	c025(%rip),%xmm2
	addsd	%xmm2,%xmm0
	movapd	%xmm0,%xmm13			/* b1 */

	/* b2 = 13/12*(s1-2s2+s3)^2 + 1/4*(s1-s3)^2 */
	movapd	%xmm10,%xmm1
	addsd	%xmm1,%xmm1
	movapd	%xmm9,%xmm0
	subsd	%xmm1,%xmm0
	addsd	%xmm11,%xmm0
	mulsd	%xmm0,%xmm0
	mulsd	C1312(%rbp),%xmm0
	movapd	%xmm9,%xmm2
	subsd	%xmm11,%xmm2
	mulsd	%xmm2,%xmm2
	mulsd	c025(%rip),%xmm2
	addsd	%xmm2,%xmm0
	movapd	%xmm0,%xmm14			/* b2 */

	/* b3 = 13/12*(s2-2s3+s4)^2 + 1/4*(3s2-4s3+s4)^2 */
	movapd	%xmm11,%xmm1
	addsd	%xmm1,%xmm1
	movapd	%xmm10,%xmm0
	subsd	%xmm1,%xmm0
	addsd	%xmm12,%xmm0
	mulsd	%xmm0,%xmm0
	mulsd	C1312(%rbp),%xmm0
	movapd	%xmm10,%xmm2
	mulsd	c3d(%rip),%xmm2
	movapd	%xmm11,%xmm3
	mulsd	c4d(%rip),%xmm3
	subsd	%xmm3,%xmm2
	addsd	%xmm12,%xmm2
	mulsd	%xmm2,%xmm2
	mulsd	c025(%rip),%xmm2
	addsd	%xmm2,%xmm0
	movapd	%xmm0,%xmm15			/* b3 */

	/* tau = |b1-b3| ; ck = 1 + tau/(bk+1e-36) */
	movapd	%xmm13,%xmm7
	subsd	%xmm15,%xmm7
	andpd	absmask(%rip),%xmm7		/* tau */

	movsd	c1e36(%rip),%xmm0
	addsd	%xmm13,%xmm0
	movapd	%xmm7,%xmm1
	divsd	%xmm0,%xmm1
	addsd	one(%rip),%xmm1
	movapd	%xmm1,%xmm13			/* c1 */
	movsd	c1e36(%rip),%xmm0
	addsd	%xmm14,%xmm0
	movapd	%xmm7,%xmm1
	divsd	%xmm0,%xmm1
	addsd	one(%rip),%xmm1
	movapd	%xmm1,%xmm14			/* c2 */
	movsd	c1e36(%rip),%xmm0
	addsd	%xmm15,%xmm0
	movapd	%xmm7,%xmm1
	divsd	%xmm0,%xmm1
	addsd	one(%rip),%xmm1
	movapd	%xmm1,%xmm15			/* c3 */

	/* ---- right-side reconstruction, d = (0.1,0.6,0.3) ---- */
	movapd	%xmm13,%xmm0
	mulsd	d01(%rip),%xmm0
	movapd	%xmm14,%xmm1
	mulsd	d06(%rip),%xmm1
	movapd	%xmm15,%xmm2
	mulsd	d03(%rip),%xmm2
	movapd	%xmm0,%xmm3
	addsd	%xmm1,%xmm3
	addsd	%xmm2,%xmm3
	divsd	%xmm3,%xmm0			/* w1 */
	divsd	%xmm3,%xmm1			/* w2 */
	divsd	%xmm3,%xmm2			/* w3 */

	movapd	%xmm8,%xmm4			/* 2*s0 - 7*s1 + 11*s2 */
	addsd	%xmm4,%xmm4
	movapd	%xmm9,%xmm5
	mulsd	c7d(%rip),%xmm5
	subsd	%xmm5,%xmm4
	movapd	%xmm10,%xmm5
	mulsd	c11d(%rip),%xmm5
	addsd	%xmm5,%xmm4
	movapd	%xmm10,%xmm5			/* -s1 + 5*s2 + 2*s3 */
	mulsd	c5d(%rip),%xmm5
	subsd	%xmm9,%xmm5
	movapd	%xmm11,%xmm6
	addsd	%xmm6,%xmm6
	addsd	%xmm6,%xmm5
	movapd	%xmm10,%xmm6			/* 2*s2 + 5*s3 - s4 */
	addsd	%xmm6,%xmm6
	movapd	%xmm11,%xmm7
	mulsd	c5d(%rip),%xmm7
	addsd	%xmm7,%xmm6
	subsd	%xmm12,%xmm6
	mulsd	%xmm0,%xmm4
	mulsd	%xmm1,%xmm5
	addsd	%xmm5,%xmm4
	mulsd	%xmm2,%xmm6
	addsd	%xmm6,%xmm4
	divsd	c6d(%rip),%xmm4
	movapd	%xmm4,%xmm7			/* r */

	/* ---- left-side reconstruction, d = (0.3,0.6,0.1) ---- */
	movapd	%xmm13,%xmm0
	mulsd	d03(%rip),%xmm0
	movapd	%xmm14,%xmm1
	mulsd	d06(%rip),%xmm1
	movapd	%xmm15,%xmm2
	mulsd	d01(%rip),%xmm2
	movapd	%xmm0,%xmm3
	addsd	%xmm1,%xmm3
	addsd	%xmm2,%xmm3
	divsd	%xmm3,%xmm0
	divsd	%xmm3,%xmm1
	divsd	%xmm3,%xmm2

	movapd	%xmm9,%xmm4			/* -s0 + 5*s1 + 2*s2 */
	mulsd	c5d(%rip),%xmm4
	subsd	%xmm8,%xmm4
	movapd	%xmm10,%xmm5
	addsd	%xmm5,%xmm5
	addsd	%xmm5,%xmm4
	movapd	%xmm9,%xmm5			/* 2*s1 + 5*s2 - s3 */
	addsd	%xmm5,%xmm5
	movapd	%xmm10,%xmm6
	mulsd	c5d(%rip),%xmm6
	addsd	%xmm6,%xmm5
	subsd	%xmm11,%xmm5
	movapd	%xmm10,%xmm6			/* 11*s2 - 7*s3 + 2*s4 */
	mulsd	c11d(%rip),%xmm6
	movapd	%xmm11,%xmm3
	mulsd	c7d(%rip),%xmm3
	subsd	%xmm3,%xmm6
	movapd	%xmm12,%xmm3
	addsd	%xmm3,%xmm3
	addsd	%xmm3,%xmm6
	mulsd	%xmm0,%xmm4
	mulsd	%xmm1,%xmm5
	addsd	%xmm5,%xmm4
	mulsd	%xmm2,%xmm6
	addsd	%xmm6,%xmm4
	divsd	c6d(%rip),%xmm4			/* l */

	/* flattening blend */
	movsd	FLATO(%rbp),%xmm1
	movsd	one(%rip),%xmm2
	subsd	%xmm1,%xmm2
	mulsd	%xmm10,%xmm2			/* (1-flat)*s2 */
	mulsd	%xmm1,%xmm7
	addsd	%xmm2,%xmm7			/* r */
	mulsd	%xmm1,%xmm4
	addsd	%xmm2,%xmm4			/* l */

	/* monotonicity:  if (r-s2)*(s2-l) <= 0 -> r = l = s2 */
	movapd	%xmm7,%xmm0
	subsd	%xmm10,%xmm0
	movapd	%xmm10,%xmm1
	subsd	%xmm4,%xmm1
	mulsd	%xmm1,%xmm0
	xorpd	%xmm2,%xmm2
	comisd	%xmm2,%xmm0
	ja	.Lmono
	movapd	%xmm10,%xmm7
	movapd	%xmm10,%xmm4
.Lmono:
	movsd	%xmm7,RB(%rbp,%rdi)
	movsd	%xmm4,RS(%rbp,%rdi)

	addq	$8,%rdi
	cmpq	$56,%rdi
	jne	.Lvarloop

	/* floors on density and pressure */
	movsd	SDO(%rbp),%xmm1
	movsd	RS+0(%rbp),%xmm0
	maxsd	%xmm1,%xmm0
	movsd	%xmm0,RS+0(%rbp)
	movsd	RB+0(%rbp),%xmm0
	maxsd	%xmm1,%xmm0
	movsd	%xmm0,RB+0(%rbp)
	movsd	SPO(%rbp),%xmm1
	movsd	RS+32(%rbp),%xmm0
	maxsd	%xmm1,%xmm0
	movsd	%xmm0,RS+32(%rbp)
	movsd	RB+32(%rbp),%xmm0
	maxsd	%xmm1,%xmm0
	movsd	%xmm0,RB+32(%rbp)
	ret

	.size	spark_faceflux, .-spark_faceflux
	.section .note.GNU-stack,"",@progbits
