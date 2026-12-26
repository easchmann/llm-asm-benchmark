/* spark_faceflux: WENO5-Z reconstruction + HLL/HLLC Riemann flux + artificial viscosity
   void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
                       double tiny, double smalldens, double smallpres, double cvisc,
                       double *flux)
   rdi=n rsi=q rdx=shock rcx=hybrid xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc
   rsp+8(after frame)=flux  -> r8 holds flux (9th integer-class arg is in r8? no: it is the
   5th integer arg => r8).  Integer args: n,q,shock,hybrid,flux -> rdi,rsi,rdx,rcx,r8.
*/

	.set	FLAT,   -8
	.set	TINYV,  -16
	.set	SDENS,  -24
	.set	SPRES,  -32
	.set	CVIS,   -40
	.set	HYBV,   -48
	.set	CLV,    -56
	.set	CRV,    -64
	.set	SLV,    -72
	.set	SRV,    -80
	.set	QSV,    -88
	.set	PSV,    -96
	.set	SVV,    -104
	.set	DVV,    -112
	.set	PRB,    -176		/* right[c-1] : 7 doubles */
	.set	LFB,    -240		/* left[c]    : 7 doubles */
	.set	RTB,    -304		/* right[c]   : 7 doubles */
	.set	ULB,    -352		/* U_L : 5 doubles */
	.set	FLB,    -392		/* F_L : 5 doubles */
	.set	URB,    -432		/* U_R */
	.set	FRB,    -472		/* F_R */
	.set	FOB,    -512		/* F out */
	.set	USB,    -552		/* U star */

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

/* ---- macro: if (x>0 && x<tiny) goto zero-flux ; xmm0=tiny, xmm1=0 ---- */
	.macro	CHKT off
	movsd	\off(%rbp), %xmm2
	ucomisd	%xmm1, %xmm2
	jbe	9f
	ucomisd	%xmm2, %xmm0
	ja	.Lzeroflux
9:
	.endm

spark_faceflux:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$640, %rsp

	movsd	%xmm0, TINYV(%rbp)
	movsd	%xmm1, SDENS(%rbp)
	movsd	%xmm2, SPRES(%rbp)
	movsd	%xmm3, CVIS(%rbp)
	movq	%rcx, HYBV(%rbp)
	movq	%rdi, %r14		/* n */
	movq	%rdx, %r15		/* shock */
	movq	%r8,  %r13		/* flux (face 0) */
	leaq	168(%rsi), %r12		/* &q[7*(c+4)] for c = -1 */
	movq	$-1, %rbx		/* c */

/* ================================================================= */
.Lcell_loop:

/* ---------------- step 1 : flattening coefficient ---------------- */
	movsd	.Lone(%rip), %xmm7	/* m = 1 */
	movq	$-56, %r10		/* 56*(j-c), j = c-1,c,c+1 */
.Lflat_loop:
	leaq	(%r12,%r10,1), %rax	/* cell j base */
	movsd	88(%rax), %xmm0		/* p[j+1] */
	subsd	-24(%rax), %xmm0
	andpd	.Labsmask(%rip), %xmm0	/* d1 */
	movsd	144(%rax), %xmm1	/* p[j+2] */
	subsd	-80(%rax), %xmm1
	andpd	.Labsmask(%rip), %xmm1	/* d2 */
	maxsd	.Ltiny99(%rip), %xmm1	/* max(d2,1e-99) */
	movsd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		/* beta */
	movsd	40(%rax), %xmm3		/* gamma[j] */
	mulsd	32(%rax), %xmm3		/* gamma*p */
	movsd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4		/* z */
	movsd	.Lc085(%rip), %xmm5
	subsd	%xmm2, %xmm5
	divsd	.Lcden1(%rip), %xmm5
	minsd	.Lone(%rip), %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm6, %xmm5		/* g */
	movsd	64(%rax), %xmm6		/* u[j+1] */
	ucomisd	-48(%rax), %xmm6	/* u[j+1] vs u[j-1] */
	jae	.Lflat_else
	movsd	.Lc075(%rip), %xmm6
	subsd	%xmm4, %xmm6
	divsd	.Lc05(%rip), %xmm6
	minsd	.Lone(%rip), %xmm6
	maxsd	%xmm6, %xmm5
	jmp	.Lflat_have
.Lflat_else:
	movsd	.Lone(%rip), %xmm5
.Lflat_have:
	minsd	%xmm5, %xmm7
	addq	$56, %r10
	cmpq	$112, %r10
	jl	.Lflat_loop
	movsd	%xmm7, FLAT(%rbp)

/* ---------------- step 2 : WENO face states ---------------- */
	xorl	%r10d, %r10d		/* 8*k */
.Lweno_loop:
	leaq	(%r12,%r10,1), %rax
	movsd	-112(%rax), %xmm0	/* s0 */
	movsd	-56(%rax), %xmm1	/* s1 */
	movsd	(%rax), %xmm2		/* s2 */
	movsd	56(%rax), %xmm3		/* s3 */
	movsd	112(%rax), %xmm4	/* s4 */

	/* b1 */
	movsd	%xmm1, %xmm5
	addsd	%xmm5, %xmm5
	movsd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.Lc1312(%rip), %xmm6
	movsd	%xmm1, %xmm5
	mulsd	.Lc4(%rip), %xmm5
	movsd	%xmm0, %xmm7
	subsd	%xmm5, %xmm7
	movsd	%xmm2, %xmm5
	mulsd	.Lc3(%rip), %xmm5
	addsd	%xmm5, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	.Lc025(%rip), %xmm7
	addsd	%xmm6, %xmm7		/* b1 */

	/* b2 */
	movsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm5
	movsd	%xmm1, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.Lc1312(%rip), %xmm6
	movsd	%xmm1, %xmm8
	subsd	%xmm3, %xmm8
	mulsd	%xmm8, %xmm8
	mulsd	.Lc025(%rip), %xmm8
	addsd	%xmm6, %xmm8		/* b2 */

	/* b3 */
	movsd	%xmm3, %xmm5
	addsd	%xmm5, %xmm5
	movsd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.Lc1312(%rip), %xmm6
	movsd	%xmm2, %xmm9
	mulsd	.Lc3(%rip), %xmm9
	movsd	%xmm3, %xmm5
	mulsd	.Lc4(%rip), %xmm5
	subsd	%xmm5, %xmm9
	addsd	%xmm4, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	.Lc025(%rip), %xmm9
	addsd	%xmm6, %xmm9		/* b3 */

	/* tau = |b1-b3| */
	movsd	%xmm7, %xmm10
	subsd	%xmm9, %xmm10
	andpd	.Labsmask(%rip), %xmm10

	/* c1,c2,c3 */
	movsd	%xmm10, %xmm11
	movsd	%xmm7, %xmm5
	addsd	.Lc1e36(%rip), %xmm5
	divsd	%xmm5, %xmm11
	addsd	.Lone(%rip), %xmm11
	movsd	%xmm10, %xmm12
	movsd	%xmm8, %xmm5
	addsd	.Lc1e36(%rip), %xmm5
	divsd	%xmm5, %xmm12
	addsd	.Lone(%rip), %xmm12
	movsd	%xmm10, %xmm13
	movsd	%xmm9, %xmm5
	addsd	.Lc1e36(%rip), %xmm5
	divsd	%xmm5, %xmm13
	addsd	.Lone(%rip), %xmm13

	/* ---- right state ---- */
	movsd	%xmm11, %xmm5
	mulsd	.Lc01(%rip), %xmm5
	movsd	%xmm12, %xmm6
	mulsd	.Lc06(%rip), %xmm6
	movsd	%xmm13, %xmm7
	mulsd	.Lc03(%rip), %xmm7
	movsd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	divsd	%xmm8, %xmm5
	divsd	%xmm8, %xmm6
	divsd	%xmm8, %xmm7
	/* (2*s0 - 7*s1 + 11*s2) */
	movsd	%xmm0, %xmm9
	addsd	%xmm9, %xmm9
	movsd	%xmm1, %xmm14
	mulsd	.Lc7(%rip), %xmm14
	subsd	%xmm14, %xmm9
	movsd	%xmm2, %xmm14
	mulsd	.Lc11(%rip), %xmm14
	addsd	%xmm14, %xmm9
	mulsd	%xmm5, %xmm9
	divsd	.Lc6(%rip), %xmm9
	/* (-s1 + 5*s2 + 2*s3) */
	movsd	%xmm2, %xmm14
	mulsd	.Lc5(%rip), %xmm14
	subsd	%xmm1, %xmm14
	movsd	%xmm3, %xmm15
	addsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	mulsd	%xmm6, %xmm14
	divsd	.Lc6(%rip), %xmm14
	addsd	%xmm14, %xmm9
	/* (2*s2 + 5*s3 - s4) */
	movsd	%xmm2, %xmm14
	addsd	%xmm14, %xmm14
	movsd	%xmm3, %xmm15
	mulsd	.Lc5(%rip), %xmm15
	addsd	%xmm15, %xmm14
	subsd	%xmm4, %xmm14
	mulsd	%xmm7, %xmm14
	divsd	.Lc6(%rip), %xmm14
	addsd	%xmm14, %xmm9		/* r */

	/* ---- left state ---- */
	movsd	%xmm11, %xmm5
	mulsd	.Lc03(%rip), %xmm5
	movsd	%xmm12, %xmm6
	mulsd	.Lc06(%rip), %xmm6
	movsd	%xmm13, %xmm7
	mulsd	.Lc01(%rip), %xmm7
	movsd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	divsd	%xmm8, %xmm5
	divsd	%xmm8, %xmm6
	divsd	%xmm8, %xmm7
	/* (-s0 + 5*s1 + 2*s2) */
	movsd	%xmm1, %xmm10
	mulsd	.Lc5(%rip), %xmm10
	subsd	%xmm0, %xmm10
	movsd	%xmm2, %xmm14
	addsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm10
	mulsd	%xmm5, %xmm10
	divsd	.Lc6(%rip), %xmm10
	/* (2*s1 + 5*s2 - s3) */
	movsd	%xmm1, %xmm14
	addsd	%xmm14, %xmm14
	movsd	%xmm2, %xmm15
	mulsd	.Lc5(%rip), %xmm15
	addsd	%xmm15, %xmm14
	subsd	%xmm3, %xmm14
	mulsd	%xmm6, %xmm14
	divsd	.Lc6(%rip), %xmm14
	addsd	%xmm14, %xmm10
	/* (11*s2 - 7*s3 + 2*s4) */
	movsd	%xmm2, %xmm14
	mulsd	.Lc11(%rip), %xmm14
	movsd	%xmm3, %xmm15
	mulsd	.Lc7(%rip), %xmm15
	subsd	%xmm15, %xmm14
	movsd	%xmm4, %xmm15
	addsd	%xmm15, %xmm15
	addsd	%xmm15, %xmm14
	mulsd	%xmm7, %xmm14
	divsd	.Lc6(%rip), %xmm14
	addsd	%xmm14, %xmm10		/* l */

	/* flattening blend */
	movsd	FLAT(%rbp), %xmm5
	movsd	.Lone(%rip), %xmm6
	subsd	%xmm5, %xmm6		/* 1-flat */
	mulsd	%xmm5, %xmm9
	movsd	%xmm2, %xmm7
	mulsd	%xmm6, %xmm7
	addsd	%xmm7, %xmm9
	mulsd	%xmm5, %xmm10
	movsd	%xmm2, %xmm7
	mulsd	%xmm6, %xmm7
	addsd	%xmm7, %xmm10

	/* monotonicity */
	movsd	%xmm9, %xmm5
	subsd	%xmm2, %xmm5
	movsd	%xmm2, %xmm6
	subsd	%xmm10, %xmm6
	mulsd	%xmm6, %xmm5
	xorpd	%xmm7, %xmm7
	ucomisd	%xmm7, %xmm5
	ja	.Lweno_keep
	movsd	%xmm2, %xmm9
	movsd	%xmm2, %xmm10
.Lweno_keep:
	movsd	%xmm9, RTB(%rbp,%r10,1)
	movsd	%xmm10, LFB(%rbp,%r10,1)
	addq	$8, %r10
	cmpq	$56, %r10
	jl	.Lweno_loop

	/* floors on rho and p */
	movsd	LFB(%rbp), %xmm0
	maxsd	SDENS(%rbp), %xmm0
	movsd	%xmm0, LFB(%rbp)
	movsd	LFB+32(%rbp), %xmm0
	maxsd	SPRES(%rbp), %xmm0
	movsd	%xmm0, LFB+32(%rbp)
	movsd	RTB(%rbp), %xmm0
	maxsd	SDENS(%rbp), %xmm0
	movsd	%xmm0, RTB(%rbp)
	movsd	RTB+32(%rbp), %xmm0
	maxsd	SPRES(%rbp), %xmm0
	movsd	%xmm0, RTB+32(%rbp)

	/* face 'c' only exists for c >= 0 */
	testq	%rbx, %rbx
	js	.Lsave_right

/* ---------------- step 3 : Riemann flux ---------------- */
	movsd	TINYV(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	CHKT	PRB
	CHKT	PRB+32
	CHKT	LFB
	CHKT	LFB+32

	/* ---- left conserved / flux ---- */
	movsd	PRB+40(%rbp), %xmm0
	mulsd	PRB+32(%rbp), %xmm0
	divsd	PRB(%rbp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, CLV(%rbp)		/* c_L */
	movsd	PRB+8(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	PRB+16(%rbp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	PRB+24(%rbp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1			/* |u|^2 */
	movsd	.Lc05(%rip), %xmm3
	mulsd	PRB(%rbp), %xmm3
	mulsd	%xmm1, %xmm3
	addsd	PRB+48(%rbp), %xmm3		/* E_L */
	movsd	PRB(%rbp), %xmm4
	movsd	%xmm4, ULB(%rbp)
	movsd	%xmm4, %xmm5
	mulsd	PRB+8(%rbp), %xmm5		/* rho*u */
	movsd	%xmm5, ULB+8(%rbp)
	movsd	%xmm4, %xmm6
	mulsd	PRB+16(%rbp), %xmm6
	movsd	%xmm6, ULB+16(%rbp)
	movsd	%xmm4, %xmm6
	mulsd	PRB+24(%rbp), %xmm6
	movsd	%xmm6, ULB+24(%rbp)
	movsd	%xmm3, ULB+32(%rbp)
	movsd	%xmm5, FLB(%rbp)
	movsd	%xmm5, %xmm6
	mulsd	PRB+8(%rbp), %xmm6
	addsd	PRB+32(%rbp), %xmm6
	movsd	%xmm6, FLB+8(%rbp)
	movsd	%xmm5, %xmm6
	mulsd	PRB+16(%rbp), %xmm6
	movsd	%xmm6, FLB+16(%rbp)
	movsd	%xmm5, %xmm6
	mulsd	PRB+24(%rbp), %xmm6
	movsd	%xmm6, FLB+24(%rbp)
	movsd	%xmm3, %xmm6
	addsd	PRB+32(%rbp), %xmm6
	mulsd	PRB+8(%rbp), %xmm6
	movsd	%xmm6, FLB+32(%rbp)

	/* ---- right conserved / flux ---- */
	movsd	LFB+40(%rbp), %xmm0
	mulsd	LFB+32(%rbp), %xmm0
	divsd	LFB(%rbp), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, CRV(%rbp)		/* c_R */
	movsd	LFB+8(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	LFB+16(%rbp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	LFB+24(%rbp), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	.Lc05(%rip), %xmm3
	mulsd	LFB(%rbp), %xmm3
	mulsd	%xmm1, %xmm3
	addsd	LFB+48(%rbp), %xmm3		/* E_R */
	movsd	LFB(%rbp), %xmm4
	movsd	%xmm4, URB(%rbp)
	movsd	%xmm4, %xmm5
	mulsd	LFB+8(%rbp), %xmm5
	movsd	%xmm5, URB+8(%rbp)
	movsd	%xmm4, %xmm6
	mulsd	LFB+16(%rbp), %xmm6
	movsd	%xmm6, URB+16(%rbp)
	movsd	%xmm4, %xmm6
	mulsd	LFB+24(%rbp), %xmm6
	movsd	%xmm6, URB+24(%rbp)
	movsd	%xmm3, URB+32(%rbp)
	movsd	%xmm5, FRB(%rbp)
	movsd	%xmm5, %xmm6
	mulsd	LFB+8(%rbp), %xmm6
	addsd	LFB+32(%rbp), %xmm6
	movsd	%xmm6, FRB+8(%rbp)
	movsd	%xmm5, %xmm6
	mulsd	LFB+16(%rbp), %xmm6
	movsd	%xmm6, FRB+16(%rbp)
	movsd	%xmm5, %xmm6
	mulsd	LFB+24(%rbp), %xmm6
	movsd	%xmm6, FRB+24(%rbp)
	movsd	%xmm3, %xmm6
	addsd	LFB+32(%rbp), %xmm6
	mulsd	LFB+8(%rbp), %xmm6
	movsd	%xmm6, FRB+32(%rbp)

	/* ---- wave speeds ---- */
	movsd	PRB+8(%rbp), %xmm0
	subsd	CLV(%rbp), %xmm0
	movsd	LFB+8(%rbp), %xmm1
	subsd	CRV(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, SLV(%rbp)		/* SL */
	movsd	PRB+8(%rbp), %xmm2
	addsd	CLV(%rbp), %xmm2
	movsd	LFB+8(%rbp), %xmm3
	addsd	CRV(%rbp), %xmm3
	maxsd	%xmm3, %xmm2
	movsd	%xmm2, SRV(%rbp)		/* SR */

	/* hybrid HLL ? */
	cmpq	$0, HYBV(%rbp)
	je	.Lnot_hybrid
	leaq	(%r15,%rbx,8), %r11
	movq	(%r11), %rax
	orq	8(%r11), %rax
	jz	.Lnot_hybrid

	/* ---- HLL ---- */
	xorpd	%xmm7, %xmm7
	movsd	SLV(%rbp), %xmm0
	ucomisd	%xmm7, %xmm0
	ja	.LcopyFL
	movsd	SRV(%rbp), %xmm1
	ucomisd	%xmm1, %xmm7
	ja	.LcopyFR
	movsd	SRV(%rbp), %xmm4
	mulsd	SLV(%rbp), %xmm4		/* SR*SL */
	movsd	SRV(%rbp), %xmm5
	subsd	SLV(%rbp), %xmm5		/* SR-SL */
	xorl	%eax, %eax
.Lhll_loop:
	movsd	FLB(%rbp,%rax,1), %xmm0
	mulsd	SRV(%rbp), %xmm0
	movsd	FRB(%rbp,%rax,1), %xmm1
	mulsd	SLV(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	URB(%rbp,%rax,1), %xmm2
	subsd	ULB(%rbp,%rax,1), %xmm2
	mulsd	%xmm4, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm5, %xmm0
	movsd	%xmm0, FOB(%rbp,%rax,1)
	addq	$8, %rax
	cmpq	$40, %rax
	jl	.Lhll_loop
	jmp	.Lvisc

.Lnot_hybrid:
	xorpd	%xmm7, %xmm7
	movsd	SLV(%rbp), %xmm0
	ucomisd	%xmm7, %xmm0
	jae	.LcopyFL

	/* ---- HLLC ---- */
	movsd	SRV(%rbp), %xmm0
	subsd	LFB+8(%rbp), %xmm0		/* SR-uR */
	movsd	SLV(%rbp), %xmm1
	subsd	PRB+8(%rbp), %xmm1		/* SL-uL */
	movsd	LFB(%rbp), %xmm2
	mulsd	LFB+8(%rbp), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	PRB(%rbp), %xmm3
	mulsd	PRB+8(%rbp), %xmm3
	mulsd	%xmm1, %xmm3
	subsd	%xmm3, %xmm2
	addsd	PRB+32(%rbp), %xmm2
	subsd	LFB+32(%rbp), %xmm2		/* numerator */
	movsd	LFB(%rbp), %xmm4
	mulsd	%xmm0, %xmm4
	movsd	PRB(%rbp), %xmm5
	mulsd	%xmm1, %xmm5
	subsd	%xmm5, %xmm4			/* denominator */
	divsd	%xmm4, %xmm2			/* qs */
	movsd	%xmm2, QSV(%rbp)
	movsd	PRB(%rbp), %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm2, %xmm7
	subsd	PRB+8(%rbp), %xmm7
	mulsd	%xmm7, %xmm6
	addsd	PRB+32(%rbp), %xmm6		/* ps */
	movsd	%xmm6, PSV(%rbp)

	xorpd	%xmm7, %xmm7
	ucomisd	%xmm7, %xmm2
	jae	.Lstar_L
	movsd	SRV(%rbp), %xmm0
	ucomisd	%xmm7, %xmm0
	jae	.Lstar_R
	jmp	.LcopyFR
.Lstar_L:
	leaq	PRB(%rbp), %r9
	leaq	ULB(%rbp), %r10
	leaq	FLB(%rbp), %r11
	movsd	SLV(%rbp), %xmm0
	jmp	.Lstar_go
.Lstar_R:
	leaq	LFB(%rbp), %r9
	leaq	URB(%rbp), %r10
	leaq	FRB(%rbp), %r11
	movsd	SRV(%rbp), %xmm0
.Lstar_go:
	movsd	%xmm0, SVV(%rbp)
	subsd	QSV(%rbp), %xmm0
	movsd	%xmm0, DVV(%rbp)		/* d = S - qs */
	movsd	SVV(%rbp), %xmm8
	subsd	8(%r9), %xmm8			/* S - u_K */
	movsd	(%r9), %xmm9
	mulsd	%xmm8, %xmm9
	divsd	DVV(%rbp), %xmm9		/* Us0 */
	movsd	%xmm9, USB(%rbp)
	movsd	%xmm9, %xmm10
	mulsd	QSV(%rbp), %xmm10
	movsd	%xmm10, USB+8(%rbp)
	movsd	(%r9), %xmm11
	mulsd	16(%r9), %xmm11
	mulsd	%xmm8, %xmm11
	divsd	DVV(%rbp), %xmm11
	movsd	%xmm11, USB+16(%rbp)
	movsd	(%r9), %xmm12
	mulsd	24(%r9), %xmm12
	mulsd	%xmm8, %xmm12
	divsd	DVV(%rbp), %xmm12
	movsd	%xmm12, USB+24(%rbp)
	movsd	32(%r10), %xmm13		/* E_K */
	mulsd	%xmm8, %xmm13
	divsd	DVV(%rbp), %xmm13
	movsd	PSV(%rbp), %xmm14
	mulsd	QSV(%rbp), %xmm14
	movsd	32(%r9), %xmm15
	mulsd	8(%r9), %xmm15
	subsd	%xmm15, %xmm14
	divsd	DVV(%rbp), %xmm14
	addsd	%xmm14, %xmm13
	movsd	%xmm13, USB+32(%rbp)
	movsd	SVV(%rbp), %xmm0
	xorl	%eax, %eax
.Lstar_add:
	movsd	USB(%rbp,%rax,1), %xmm1
	subsd	(%r10,%rax,1), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	(%r11,%rax,1), %xmm1
	movsd	%xmm1, FOB(%rbp,%rax,1)
	addq	$8, %rax
	cmpq	$40, %rax
	jl	.Lstar_add
	jmp	.Lvisc

.LcopyFL:
	movupd	FLB(%rbp), %xmm0
	movupd	%xmm0, FOB(%rbp)
	movupd	FLB+16(%rbp), %xmm0
	movupd	%xmm0, FOB+16(%rbp)
	movsd	FLB+32(%rbp), %xmm0
	movsd	%xmm0, FOB+32(%rbp)
	jmp	.Lvisc

.LcopyFR:
	movupd	FRB(%rbp), %xmm0
	movupd	%xmm0, FOB(%rbp)
	movupd	FRB+16(%rbp), %xmm0
	movupd	%xmm0, FOB+16(%rbp)
	movsd	FRB+32(%rbp), %xmm0
	movsd	%xmm0, FOB+32(%rbp)
	jmp	.Lvisc

.Lzeroflux:
	xorpd	%xmm0, %xmm0
	movupd	%xmm0, FOB(%rbp)
	movupd	%xmm0, FOB+16(%rbp)
	movsd	%xmm0, FOB+32(%rbp)

/* ---------------- step 4 : artificial viscosity ---------------- */
.Lvisc:
	leaq	-56(%r12), %rax			/* cell f-1 */
	movsd	8(%rax), %xmm0
	subsd	8(%r12), %xmm0			/* -(uB-uA) */
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	CVIS(%rbp), %xmm0		/* nu */
	movsd	(%rax), %xmm1			/* rhoA */
	movsd	(%r12), %xmm2			/* rhoB */
	/* mass */
	movsd	%xmm1, %xmm3
	subsd	%xmm2, %xmm3
	mulsd	%xmm0, %xmm3
	addsd	FOB(%rbp), %xmm3
	movsd	%xmm3, (%r13)
	/* x-momentum */
	movsd	%xmm1, %xmm3
	mulsd	8(%rax), %xmm3
	movsd	%xmm2, %xmm4
	mulsd	8(%r12), %xmm4
	subsd	%xmm4, %xmm3
	mulsd	%xmm0, %xmm3
	addsd	FOB+8(%rbp), %xmm3
	movsd	%xmm3, 8(%r13)
	/* y-momentum */
	movsd	%xmm1, %xmm3
	mulsd	16(%rax), %xmm3
	movsd	%xmm2, %xmm4
	mulsd	16(%r12), %xmm4
	subsd	%xmm4, %xmm3
	mulsd	%xmm0, %xmm3
	addsd	FOB+16(%rbp), %xmm3
	movsd	%xmm3, 16(%r13)
	/* z-momentum */
	movsd	%xmm1, %xmm3
	mulsd	24(%rax), %xmm3
	movsd	%xmm2, %xmm4
	mulsd	24(%r12), %xmm4
	subsd	%xmm4, %xmm3
	mulsd	%xmm0, %xmm3
	addsd	FOB+24(%rbp), %xmm3
	movsd	%xmm3, 24(%r13)
	/* energy */
	movsd	8(%rax), %xmm3
	mulsd	%xmm3, %xmm3
	movsd	16(%rax), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	24(%rax), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm1, %xmm5
	mulsd	.Lc05(%rip), %xmm5
	mulsd	%xmm3, %xmm5
	addsd	48(%rax), %xmm5			/* C_A energy */
	movsd	8(%r12), %xmm3
	mulsd	%xmm3, %xmm3
	movsd	16(%r12), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	24(%r12), %xmm4
	mulsd	%xmm4, %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm2, %xmm6
	mulsd	.Lc05(%rip), %xmm6
	mulsd	%xmm3, %xmm6
	addsd	48(%r12), %xmm6			/* C_B energy */
	subsd	%xmm6, %xmm5
	mulsd	%xmm0, %xmm5
	addsd	FOB+32(%rbp), %xmm5
	movsd	%xmm5, 32(%r13)

	addq	$40, %r13

/* ---------------- advance ---------------- */
.Lsave_right:
	movupd	RTB(%rbp), %xmm0
	movupd	%xmm0, PRB(%rbp)
	movupd	RTB+16(%rbp), %xmm0
	movupd	%xmm0, PRB+16(%rbp)
	movupd	RTB+32(%rbp), %xmm0
	movupd	%xmm0, PRB+32(%rbp)
	movsd	RTB+48(%rbp), %xmm0
	movsd	%xmm0, PRB+48(%rbp)

	addq	$56, %r12
	incq	%rbx
	cmpq	%r14, %rbx
	jle	.Lcell_loop

	movq	%rbp, %rsp
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	spark_faceflux, .-spark_faceflux

	.section	.rodata
	.align	16
.Labsmask:
	.quad	0x7FFFFFFFFFFFFFFF
	.quad	0x7FFFFFFFFFFFFFFF
	.align	8
.Lone:	.quad	0x3FF0000000000000	/* 1.0 */
.Lc05:	.quad	0x3FE0000000000000	/* 0.5 */
.Lc025:	.quad	0x3FD0000000000000	/* 0.25 */
.Lc3:	.quad	0x4008000000000000	/* 3.0 */
.Lc4:	.quad	0x4010000000000000	/* 4.0 */
.Lc5:	.quad	0x4014000000000000	/* 5.0 */
.Lc6:	.quad	0x4018000000000000	/* 6.0 */
.Lc7:	.quad	0x401C000000000000	/* 7.0 */
.Lc11:	.quad	0x4026000000000000	/* 11.0 */
.Lc1312:.quad	0x3FF1555555555555	/* 13.0/12.0 */
.Lc085:	.quad	0x3FEB333333333333	/* 0.85 */
.Lc075:	.quad	0x3FE8000000000000	/* 0.75 */
.Lcden1:.quad	0x3FB9999999999998	/* 0.85 - 0.75 */
.Lc01:	.double	0.1
.Lc03:	.double	0.3
.Lc06:	.double	0.6
.Ltiny99:.double 1e-99
.Lc1e36:.double	1e-36
	.section	.note.GNU-stack,"",@progbits
