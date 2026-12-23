/* ni_faceflux - x86-64 System V ABI, AT&T syntax, SSE2 (no AVX-512)
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 *   rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
 *   xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 */

/* ---------------- stack frame offsets from %rbp ---------------- */
#define N        -8
#define QPTR     -16
#define SHOCKP   -24
#define HYBRID   -32
#define FLUXP    -40
#define TINY     -48
#define SMALLD   -56
#define SMALLP   -64
#define CVISC    -72
#define CVAR     -80
#define QCELL    -88
#define FPTR     -96
#define FVAL     -104
#define HLLF     -112
#define SLV      -120
#define SRV      -128
#define TMP0     -136
#define TMP1     -144
#define CP1      -152
#define CP2      -160
#define CP3      -168
#define CM1      -176
#define CM2      -184
#define CM3      -192
#define LPTR     -200
#define RPTR     -208
#define OUTP     -216
#define BOUNDV   -224
#define PREVP    -288          /* 7 doubles */
#define QMA      -352
#define QPA      -416
#define ULA      -480
#define URA      -544
#define FLA      -608
#define FRA      -672
#define USA      -736
#define UAA      -800
#define UBA      -864

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	/* save callee-saved regs FIRST, then set up frame pointer, so that
	   the negative-offset frame slots do not collide with the saves */
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$1024, %rsp
	andq	$-16, %rsp

	movq	%rdi, N(%rbp)
	movq	%rsi, QPTR(%rbp)
	movq	%rdx, SHOCKP(%rbp)
	movq	%rcx, HYBRID(%rbp)
	movq	%r8,  FLUXP(%rbp)
	movsd	%xmm0, TINY(%rbp)
	movsd	%xmm1, SMALLD(%rbp)
	movsd	%xmm2, SMALLP(%rbp)
	movsd	%xmm3, CVISC(%rbp)

	movq	$-1, CVAR(%rbp)

/* =================== loop over c = -1 .. n =================== */
.Lcloop:
	movq	CVAR(%rbp), %rbx
	cmpq	N(%rbp), %rbx
	jg	.Ldone

	/* r12 = &Q(c,0) = q + 56*(c+3) */
	leaq	3(%rbx), %rax
	imulq	$56, %rax, %rax
	addq	QPTR(%rbp), %rax
	movq	%rax, %r12
	movq	%r12, QCELL(%rbp)

/* --------------------- flattening(q, c) --------------------- */
	/* dp = |Q(c+1,PRES) - Q(c-1,PRES)|   PRES offset = 32 */
	movsd	88(%r12), %xmm0
	subsd	-24(%r12), %xmm0
	andpd	.Labsmask(%rip), %xmm0
	/* dp2 = |Q(c+2,PRES) - Q(c-2,PRES)| */
	movsd	144(%r12), %xmm1
	subsd	-80(%r12), %xmm1
	andpd	.Labsmask(%rip), %xmm1
	/* denominator = dp2 > 1e-99 ? dp2 : 1e-99 */
	movsd	.Le99(%rip), %xmm2
	comisd	%xmm2, %xmm1
	ja	.Lfl_d_ok
	movapd	%xmm2, %xmm1
.Lfl_d_ok:
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2			/* b */
	/* z = dp / (gamc * pres) */
	movsd	40(%r12), %xmm3
	mulsd	32(%r12), %xmm3
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4			/* z */

	/* a = clamp((0.85 - b)/0.10, 0, 1) */
	movsd	.Lc85(%rip), %xmm5
	subsd	%xmm2, %xmm5
	divsd	.Lc010(%rip), %xmm5
	movsd	.Lone(%rip), %xmm6
	comisd	%xmm6, %xmm5			/* a < 1 ? */
	jb	.Lfl_a1
	movapd	%xmm6, %xmm5
.Lfl_a1:
	xorpd	%xmm7, %xmm7
	comisd	%xmm7, %xmm5			/* a > 0 ? */
	ja	.Lfl_a2
	movapd	%xmm7, %xmm5
.Lfl_a2:					/* xmm5 = a */

	movsd	.Lone(%rip), %xmm8		/* f = 1.0 */
	movsd	64(%r12), %xmm9			/* Q(c+1,VELX) */
	movsd	8(%r12), %xmm10			/* Q(c,VELX) */
	comisd	%xmm9, %xmm10			/* Q(c,VELX) > Q(c+1,VELX) ? */
	jbe	.Lfl_nof
	movsd	.Lc75(%rip), %xmm11
	subsd	%xmm4, %xmm11
	divsd	.Lc050(%rip), %xmm11
	movsd	.Lone(%rip), %xmm12
	comisd	%xmm12, %xmm11			/* fz < 1 ? */
	jb	.Lfl_fz1
	movapd	%xmm12, %xmm11
.Lfl_fz1:
	movapd	%xmm11, %xmm8			/* f = fz */
	comisd	%xmm11, %xmm5			/* a > fz ? */
	jbe	.Lfl_nof
	movapd	%xmm5, %xmm8			/* f = a */
.Lfl_nof:
	movsd	.Lone(%rip), %xmm13
	comisd	%xmm13, %xmm8			/* f < 1 ? */
	jb	.Lfl_store
	movapd	%xmm13, %xmm8
.Lfl_store:
	movsd	%xmm8, FVAL(%rbp)

/* ------------------- reconstruct(q, c, f) ------------------- */
	xorl	%r13d, %r13d			/* v = 0 */
.Lvloop:
	leaq	(%r12,%r13,8), %r14		/* &Q(c,v) */
	movsd	-112(%r14), %xmm0		/* s0 */
	movsd	-56(%r14), %xmm1		/* s1 */
	movsd	(%r14), %xmm2			/* s2 */
	movsd	56(%r14), %xmm3			/* s3 */
	movsd	112(%r14), %xmm4		/* s4 */

	/* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
	movapd	%xmm0, %xmm5
	mulsd	.Ltwo(%rip), %xmm5
	movsd	.Lsev(%rip), %xmm6
	mulsd	%xmm1, %xmm6
	subsd	%xmm6, %xmm5
	movsd	.Lelv(%rip), %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	divsd	.Lsix(%rip), %xmm5
	movsd	%xmm5, CP1(%rbp)

	/* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
	movsd	.Lfive(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	movapd	%xmm1, %xmm6
	xorpd	.Lsignbit(%rip), %xmm6		/* -s1 */
	addsd	%xmm5, %xmm6
	movapd	%xmm3, %xmm5
	mulsd	.Ltwo(%rip), %xmm5
	addsd	%xmm5, %xmm6
	divsd	.Lsix(%rip), %xmm6
	movsd	%xmm6, CP2(%rbp)

	/* cp3 = (2*s2 + 5*s3 - s4)/6 */
	movapd	%xmm2, %xmm5
	mulsd	.Ltwo(%rip), %xmm5
	movsd	.Lfive(%rip), %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm4, %xmm5
	divsd	.Lsix(%rip), %xmm5
	movsd	%xmm5, CP3(%rbp)

	/* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
	movsd	.Lfive(%rip), %xmm5
	mulsd	%xmm1, %xmm5
	movapd	%xmm0, %xmm6
	xorpd	.Lsignbit(%rip), %xmm6		/* -s0 */
	addsd	%xmm5, %xmm6
	movapd	%xmm2, %xmm5
	mulsd	.Ltwo(%rip), %xmm5
	addsd	%xmm5, %xmm6
	divsd	.Lsix(%rip), %xmm6
	movsd	%xmm6, CM1(%rbp)

	/* cm2 = (2*s1 + 5*s2 - s3)/6 */
	movapd	%xmm1, %xmm5
	mulsd	.Ltwo(%rip), %xmm5
	movsd	.Lfive(%rip), %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm3, %xmm5
	divsd	.Lsix(%rip), %xmm5
	movsd	%xmm5, CM2(%rbp)

	/* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
	movsd	.Lelv(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	movsd	.Lsev(%rip), %xmm6
	mulsd	%xmm3, %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm4, %xmm6
	mulsd	.Ltwo(%rip), %xmm6
	addsd	%xmm6, %xmm5
	divsd	.Lsix(%rip), %xmm5
	movsd	%xmm5, CM3(%rbp)

	/* b1: t = s0 - 2*s1 + s2 ; u = s0 - 4*s1 + 3*s2 */
	movapd	%xmm1, %xmm5
	mulsd	.Ltwo(%rip), %xmm5
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6			/* t */
	movsd	.Lfour(%rip), %xmm7
	mulsd	%xmm1, %xmm7
	movapd	%xmm0, %xmm8
	subsd	%xmm7, %xmm8
	movsd	.Lthree(%rip), %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm8			/* u */
	mulsd	%xmm6, %xmm6
	movsd	.L1312(%rip), %xmm7
	mulsd	%xmm6, %xmm7
	mulsd	%xmm8, %xmm8
	mulsd	.Lquart(%rip), %xmm8
	addsd	%xmm8, %xmm7
	movapd	%xmm7, %xmm13			/* b1 */

	/* b2: t = s1 - 2*s2 + s3 ; u = s1 - s3 */
	movapd	%xmm2, %xmm5
	mulsd	.Ltwo(%rip), %xmm5
	movapd	%xmm1, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm3, %xmm6			/* t */
	movapd	%xmm1, %xmm8
	subsd	%xmm3, %xmm8			/* u */
	mulsd	%xmm6, %xmm6
	movsd	.L1312(%rip), %xmm7
	mulsd	%xmm6, %xmm7
	mulsd	%xmm8, %xmm8
	mulsd	.Lquart(%rip), %xmm8
	addsd	%xmm8, %xmm7
	movapd	%xmm7, %xmm14			/* b2 */

	/* b3: t = s2 - 2*s3 + s4 ; u = 3*s2 - 4*s3 + s4 */
	movapd	%xmm3, %xmm5
	mulsd	.Ltwo(%rip), %xmm5
	movapd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6			/* t */
	movsd	.Lthree(%rip), %xmm7
	mulsd	%xmm2, %xmm7
	movsd	.Lfour(%rip), %xmm8
	mulsd	%xmm3, %xmm8
	subsd	%xmm8, %xmm7
	addsd	%xmm4, %xmm7			/* u */
	mulsd	%xmm6, %xmm6
	movsd	.L1312(%rip), %xmm9
	mulsd	%xmm6, %xmm9
	mulsd	%xmm7, %xmm7
	mulsd	.Lquart(%rip), %xmm7
	addsd	%xmm7, %xmm9
	movapd	%xmm9, %xmm15			/* b3 */

	/* tau = |b1 - b3| */
	movapd	%xmm13, %xmm5
	subsd	%xmm15, %xmm5
	andpd	.Labsmask(%rip), %xmm5		/* tau */

	/* b1 = 1 + tau/(b1 + 1e-36), etc. */
	addsd	.Le36(%rip), %xmm13
	movapd	%xmm5, %xmm6
	divsd	%xmm13, %xmm6
	addsd	.Lone(%rip), %xmm6
	movapd	%xmm6, %xmm13

	addsd	.Le36(%rip), %xmm14
	movapd	%xmm5, %xmm6
	divsd	%xmm14, %xmm6
	addsd	.Lone(%rip), %xmm6
	movapd	%xmm6, %xmm14

	addsd	.Le36(%rip), %xmm15
	movapd	%xmm5, %xmm6
	divsd	%xmm15, %xmm6
	addsd	.Lone(%rip), %xmm6
	movapd	%xmm6, %xmm15

	/* up: w1 = 0.1*b1, w2 = 0.6*b2, w3 = 0.3*b3 */
	movsd	.Lp1(%rip), %xmm5
	mulsd	%xmm13, %xmm5
	movsd	.Lp6(%rip), %xmm6
	mulsd	%xmm14, %xmm6
	movsd	.Lp3(%rip), %xmm7
	mulsd	%xmm15, %xmm7
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8			/* sum */
	divsd	%xmm8, %xmm5
	divsd	%xmm8, %xmm6
	divsd	%xmm8, %xmm7
	mulsd	CP1(%rbp), %xmm5
	mulsd	CP2(%rbp), %xmm6
	mulsd	CP3(%rbp), %xmm7
	addsd	%xmm6, %xmm5
	addsd	%xmm7, %xmm5
	movapd	%xmm5, %xmm11			/* up */

	/* um: w1 = 0.3*b1, w2 = 0.6*b2, w3 = 0.1*b3 */
	movsd	.Lp3(%rip), %xmm5
	mulsd	%xmm13, %xmm5
	movsd	.Lp6(%rip), %xmm6
	mulsd	%xmm14, %xmm6
	movsd	.Lp1(%rip), %xmm7
	mulsd	%xmm15, %xmm7
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8			/* sum */
	divsd	%xmm8, %xmm5
	divsd	%xmm8, %xmm6
	divsd	%xmm8, %xmm7
	mulsd	CM1(%rbp), %xmm5
	mulsd	CM2(%rbp), %xmm6
	mulsd	CM3(%rbp), %xmm7
	addsd	%xmm6, %xmm5
	addsd	%xmm7, %xmm5
	movapd	%xmm5, %xmm12			/* um */

	/* flattening blend */
	movsd	FVAL(%rbp), %xmm9		/* f */
	movsd	.Lone(%rip), %xmm10
	subsd	%xmm9, %xmm10			/* 1 - f */
	mulsd	%xmm9, %xmm12
	movapd	%xmm10, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm12			/* um */
	mulsd	%xmm9, %xmm11
	movapd	%xmm10, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm11			/* up */

	/* if ((up - s2)*(s2 - um) <= 0) um = up = s2 */
	movapd	%xmm11, %xmm5
	subsd	%xmm2, %xmm5
	movapd	%xmm2, %xmm6
	subsd	%xmm12, %xmm6
	mulsd	%xmm6, %xmm5
	xorpd	%xmm7, %xmm7
	comisd	%xmm5, %xmm7			/* 0 vs prod */
	jb	.Lv_keep			/* 0 < prod -> keep */
	movapd	%xmm2, %xmm12
	movapd	%xmm2, %xmm11
.Lv_keep:
	leaq	QMA(%rbp), %rax
	movsd	%xmm12, (%rax,%r13,8)
	leaq	QPA(%rbp), %rax
	movsd	%xmm11, (%rax,%r13,8)

	incq	%r13
	cmpq	$7, %r13
	jl	.Lvloop

	/* floors on density and pressure */
	movsd	SMALLD(%rbp), %xmm0
	movsd	QMA+0(%rbp), %xmm1
	comisd	%xmm0, %xmm1
	jae	.Lfl1
	movsd	%xmm0, QMA+0(%rbp)
.Lfl1:
	movsd	SMALLP(%rbp), %xmm0
	movsd	QMA+32(%rbp), %xmm1
	comisd	%xmm0, %xmm1
	jae	.Lfl2
	movsd	%xmm0, QMA+32(%rbp)
.Lfl2:
	movsd	SMALLD(%rbp), %xmm0
	movsd	QPA+0(%rbp), %xmm1
	comisd	%xmm0, %xmm1
	jae	.Lfl3
	movsd	%xmm0, QPA+0(%rbp)
.Lfl3:
	movsd	SMALLP(%rbp), %xmm0
	movsd	QPA+32(%rbp), %xmm1
	comisd	%xmm0, %xmm1
	jae	.Lfl4
	movsd	%xmm0, QPA+32(%rbp)
.Lfl4:

/* ------------------- if (c >= 0) flux work ------------------- */
	movq	CVAR(%rbp), %rbx
	testq	%rbx, %rbx
	js	.Lshift

	/* F = flux + 5*c */
	leaq	(%rbx,%rbx,4), %rax
	shlq	$3, %rax
	addq	FLUXP(%rbp), %rax
	movq	%rax, FPTR(%rbp)

	/* hll = hybrid && (shock[c] || shock[c+1]) */
	xorl	%eax, %eax
	cmpq	$0, HYBRID(%rbp)
	je	.Lhllset
	movq	SHOCKP(%rbp), %rcx
	cmpq	$0, (%rcx,%rbx,8)
	jne	.Lhll1
	cmpq	$0, 8(%rcx,%rbx,8)
	je	.Lhllset
.Lhll1:
	movl	$1, %eax
.Lhllset:
	movq	%rax, HLLF(%rbp)

	/* ---------- riemann(prevp, qm, hll, tiny, F) ---------- */
	leaq	PREVP(%rbp), %r8		/* L */
	leaq	QMA(%rbp), %r9			/* R */
	movq	FPTR(%rbp), %r10		/* F */
	movq	%r8, LPTR(%rbp)
	movq	%r9, RPTR(%rbp)
	movq	%r10, OUTP(%rbp)

	/* m = min(L.dens, R.dens, L.pres, R.pres); if (m < tiny) F = 0 */
	movsd	0(%r8), %xmm0
	movsd	0(%r9), %xmm1
	comisd	%xmm0, %xmm1
	jae	.Lm1
	movapd	%xmm1, %xmm0
.Lm1:
	movsd	32(%r8), %xmm1
	comisd	%xmm0, %xmm1
	jae	.Lm2
	movapd	%xmm1, %xmm0
.Lm2:
	movsd	32(%r9), %xmm1
	comisd	%xmm0, %xmm1
	jae	.Lm3
	movapd	%xmm1, %xmm0
.Lm3:
	movsd	TINY(%rbp), %xmm1
	comisd	%xmm1, %xmm0			/* m >= tiny ? */
	jae	.Lrok
	xorpd	%xmm1, %xmm1
	movsd	%xmm1, 0(%r10)
	movsd	%xmm1, 8(%r10)
	movsd	%xmm1, 16(%r10)
	movsd	%xmm1, 24(%r10)
	movsd	%xmm1, 32(%r10)
	jmp	.Lvisc
.Lrok:
	/* al, ar */
	movsd	40(%r8), %xmm0
	mulsd	32(%r8), %xmm0
	divsd	0(%r8), %xmm0
	sqrtsd	%xmm0, %xmm0			/* al */
	movsd	40(%r9), %xmm1
	mulsd	32(%r9), %xmm1
	divsd	0(%r9), %xmm1
	sqrtsd	%xmm1, %xmm1			/* ar */

	/* sl = min(L.velx-al, R.velx-ar) */
	movsd	8(%r8), %xmm2
	subsd	%xmm0, %xmm2
	movsd	8(%r9), %xmm3
	subsd	%xmm1, %xmm3
	comisd	%xmm3, %xmm2			/* L- < R- ? */
	jb	.Lsl1
	movapd	%xmm3, %xmm2
.Lsl1:
	movsd	%xmm2, SLV(%rbp)
	/* sr = max(L.velx+al, R.velx+ar) */
	movsd	8(%r8), %xmm2
	addsd	%xmm0, %xmm2
	movsd	8(%r9), %xmm3
	addsd	%xmm1, %xmm3
	comisd	%xmm3, %xmm2			/* L+ > R+ ? */
	ja	.Lsr1
	movapd	%xmm3, %xmm2
.Lsr1:
	movsd	%xmm2, SRV(%rbp)

	/* cons(L, ul) */
	movq	%r8, %r14
	leaq	ULA(%rbp), %r15
	movsd	0(%r14), %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	8(%r14), %xmm1
	movsd	16(%r14), %xmm2
	movsd	24(%r14), %xmm3
	movapd	%xmm1, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 8(%r15)
	movapd	%xmm2, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 16(%r15)
	movapd	%xmm3, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 24(%r15)
	mulsd	%xmm1, %xmm1
	mulsd	%xmm2, %xmm2
	mulsd	%xmm3, %xmm3
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	.Lhalf(%rip), %xmm1
	addsd	48(%r14), %xmm1
	movsd	%xmm1, 32(%r15)

	/* cons(R, ur) */
	movq	%r9, %r14
	leaq	URA(%rbp), %r15
	movsd	0(%r14), %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	8(%r14), %xmm1
	movsd	16(%r14), %xmm2
	movsd	24(%r14), %xmm3
	movapd	%xmm1, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 8(%r15)
	movapd	%xmm2, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 16(%r15)
	movapd	%xmm3, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 24(%r15)
	mulsd	%xmm1, %xmm1
	mulsd	%xmm2, %xmm2
	mulsd	%xmm3, %xmm3
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	.Lhalf(%rip), %xmm1
	addsd	48(%r14), %xmm1
	movsd	%xmm1, 32(%r15)

	/* phys(L, ul, fl) */
	movsd	8(%r8), %xmm0			/* un */
	leaq	ULA(%rbp), %r14
	leaq	FLA(%rbp), %r15
	movsd	0(%r14), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 0(%r15)
	movsd	8(%r14), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	32(%r8), %xmm1
	movsd	%xmm1, 8(%r15)
	movsd	16(%r14), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 16(%r15)
	movsd	24(%r14), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 24(%r15)
	movsd	32(%r14), %xmm1
	addsd	32(%r8), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 32(%r15)

	/* phys(R, ur, fr) */
	movsd	8(%r9), %xmm0
	leaq	URA(%rbp), %r14
	leaq	FRA(%rbp), %r15
	movsd	0(%r14), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 0(%r15)
	movsd	8(%r14), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	32(%r9), %xmm1
	movsd	%xmm1, 8(%r15)
	movsd	16(%r14), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 16(%r15)
	movsd	24(%r14), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 24(%r15)
	movsd	32(%r14), %xmm1
	addsd	32(%r9), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 32(%r15)

	cmpq	$0, HLLF(%rbp)
	je	.Lhllc

/* ---------------- HLL ---------------- */
	xorpd	%xmm7, %xmm7
	movsd	SLV(%rbp), %xmm0
	comisd	%xmm7, %xmm0			/* sl > 0 ? */
	ja	.Lcopyfl
	movsd	SRV(%rbp), %xmm0
	comisd	%xmm7, %xmm0			/* sr < 0 ? */
	jb	.Lcopyfr

	movsd	SLV(%rbp), %xmm10		/* sl */
	movsd	SRV(%rbp), %xmm11		/* sr */
	movapd	%xmm11, %xmm12
	subsd	%xmm10, %xmm12			/* sr - sl */
	movapd	%xmm11, %xmm13
	mulsd	%xmm10, %xmm13			/* sr*sl */
	leaq	FLA(%rbp), %r14
	leaq	FRA(%rbp), %r15
	xorl	%eax, %eax
.Lhllavg:
	movsd	(%r14,%rax,8), %xmm0
	mulsd	%xmm11, %xmm0			/* sr*fl */
	movsd	(%r15,%rax,8), %xmm1
	mulsd	%xmm10, %xmm1			/* sl*fr */
	subsd	%xmm1, %xmm0
	leaq	URA(%rbp), %rcx
	movsd	(%rcx,%rax,8), %xmm2
	leaq	ULA(%rbp), %rcx
	subsd	(%rcx,%rax,8), %xmm2
	mulsd	%xmm13, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm12, %xmm0
	movsd	%xmm0, (%r10,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jl	.Lhllavg
	jmp	.Lvisc

/* ---------------- HLLC ---------------- */
.Lhllc:
	xorpd	%xmm7, %xmm7
	movsd	SLV(%rbp), %xmm0
	comisd	%xmm7, %xmm0			/* sl >= 0 ? */
	jae	.Lcopyfl
	movsd	SRV(%rbp), %xmm0
	comisd	%xmm7, %xmm0			/* sr < 0 ? */
	jb	.Lcopyfr

	/* lm, rm */
	movsd	SLV(%rbp), %xmm0
	subsd	8(%r8), %xmm0
	mulsd	0(%r8), %xmm0			/* lm */
	movsd	SRV(%rbp), %xmm1
	subsd	8(%r9), %xmm1
	mulsd	0(%r9), %xmm1			/* rm */
	/* contact */
	movapd	%xmm1, %xmm2
	mulsd	8(%r9), %xmm2
	movapd	%xmm0, %xmm3
	mulsd	8(%r8), %xmm3
	subsd	%xmm3, %xmm2
	addsd	32(%r8), %xmm2
	subsd	32(%r9), %xmm2
	movapd	%xmm1, %xmm3
	subsd	%xmm0, %xmm3
	divsd	%xmm3, %xmm2			/* contact */
	/* pstar = lm*(contact - L.velx) + L.pres */
	movapd	%xmm2, %xmm4
	subsd	8(%r8), %xmm4
	mulsd	%xmm0, %xmm4
	addsd	32(%r8), %xmm4			/* pstar */
	movsd	%xmm2, TMP0(%rbp)
	movsd	%xmm4, TMP1(%rbp)

	xorpd	%xmm7, %xmm7
	comisd	%xmm7, %xmm2			/* contact >= 0 ? */
	jb	.Lrstar

	movq	%r8, %r14			/* q = L */
	leaq	ULA(%rbp), %r15			/* u = ul */
	leaq	FLA(%rbp), %rdx			/* base flux */
	movsd	SLV(%rbp), %xmm5		/* bound = sl */
	jmp	.Lstarbody
.Lrstar:
	movq	%r9, %r14
	leaq	URA(%rbp), %r15
	leaq	FRA(%rbp), %rdx
	movsd	SRV(%rbp), %xmm5
.Lstarbody:
	movsd	%xmm5, BOUNDV(%rbp)		/* save bound */
	movsd	8(%r14), %xmm0			/* un */
	movapd	%xmm5, %xmm1
	subsd	%xmm0, %xmm1			/* numer */
	movapd	%xmm5, %xmm2
	subsd	TMP0(%rbp), %xmm2		/* denom */
	leaq	USA(%rbp), %rcx

	movsd	0(%r14), %xmm3			/* dens */
	mulsd	%xmm1, %xmm3
	divsd	%xmm2, %xmm3
	movsd	%xmm3, 0(%rcx)			/* us0 */
	movapd	%xmm3, %xmm4
	mulsd	TMP0(%rbp), %xmm4
	movsd	%xmm4, 8(%rcx)			/* us1 */
	movsd	16(%r15), %xmm3
	mulsd	%xmm1, %xmm3
	divsd	%xmm2, %xmm3
	movsd	%xmm3, 16(%rcx)			/* us2 */
	movsd	24(%r15), %xmm3
	mulsd	%xmm1, %xmm3
	divsd	%xmm2, %xmm3
	movsd	%xmm3, 24(%rcx)			/* us3 */
	movsd	32(%r15), %xmm3
	mulsd	%xmm1, %xmm3
	movsd	TMP1(%rbp), %xmm4
	mulsd	TMP0(%rbp), %xmm4
	addsd	%xmm4, %xmm3
	movsd	32(%r14), %xmm4
	mulsd	%xmm0, %xmm4
	subsd	%xmm4, %xmm3
	divsd	%xmm2, %xmm3
	movsd	%xmm3, 32(%rcx)			/* us4 */

	movsd	BOUNDV(%rbp), %xmm5
	xorl	%eax, %eax
.Lstarloop:
	movsd	(%rcx,%rax,8), %xmm0
	subsd	(%r15,%rax,8), %xmm0
	mulsd	%xmm5, %xmm0
	addsd	(%rdx,%rax,8), %xmm0
	movsd	%xmm0, (%r10,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jl	.Lstarloop
	jmp	.Lvisc

.Lcopyfl:
	leaq	FLA(%rbp), %rax
	movsd	0(%rax), %xmm0
	movsd	%xmm0, 0(%r10)
	movsd	8(%rax), %xmm0
	movsd	%xmm0, 8(%r10)
	movsd	16(%rax), %xmm0
	movsd	%xmm0, 16(%r10)
	movsd	24(%rax), %xmm0
	movsd	%xmm0, 24(%r10)
	movsd	32(%rax), %xmm0
	movsd	%xmm0, 32(%r10)
	jmp	.Lvisc
.Lcopyfr:
	leaq	FRA(%rbp), %rax
	movsd	0(%rax), %xmm0
	movsd	%xmm0, 0(%r10)
	movsd	8(%rax), %xmm0
	movsd	%xmm0, 8(%r10)
	movsd	16(%rax), %xmm0
	movsd	%xmm0, 16(%r10)
	movsd	24(%rax), %xmm0
	movsd	%xmm0, 24(%r10)
	movsd	32(%rax), %xmm0
	movsd	%xmm0, 32(%r10)

/* ---------------- artificial viscosity ---------------- */
.Lvisc:
	movsd	CVISC(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jp	.Lviscdo
	je	.Lshift
.Lviscdo:
	movq	QCELL(%rbp), %r12
	leaq	-56(%r12), %r8			/* a = &Q(c-1,0) */
	movq	%r12, %r9			/* b = &Q(c,0) */

	movsd	8(%r8), %xmm2
	subsd	8(%r9), %xmm2			/* d */
	xorpd	%xmm3, %xmm3
	comisd	%xmm3, %xmm2			/* d > 0 ? */
	ja	.Lvd_ok
	movapd	%xmm3, %xmm2
.Lvd_ok:
	mulsd	CVISC(%rbp), %xmm2		/* nu */
	movsd	%xmm2, TMP0(%rbp)

	/* cons(a, ua) */
	movq	%r8, %r14
	leaq	UAA(%rbp), %r15
	movsd	0(%r14), %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	8(%r14), %xmm1
	movsd	16(%r14), %xmm2
	movsd	24(%r14), %xmm3
	movapd	%xmm1, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 8(%r15)
	movapd	%xmm2, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 16(%r15)
	movapd	%xmm3, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 24(%r15)
	mulsd	%xmm1, %xmm1
	mulsd	%xmm2, %xmm2
	mulsd	%xmm3, %xmm3
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	.Lhalf(%rip), %xmm1
	addsd	48(%r14), %xmm1
	movsd	%xmm1, 32(%r15)

	/* cons(b, ub) */
	movq	%r9, %r14
	leaq	UBA(%rbp), %r15
	movsd	0(%r14), %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	8(%r14), %xmm1
	movsd	16(%r14), %xmm2
	movsd	24(%r14), %xmm3
	movapd	%xmm1, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 8(%r15)
	movapd	%xmm2, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 16(%r15)
	movapd	%xmm3, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 24(%r15)
	mulsd	%xmm1, %xmm1
	mulsd	%xmm2, %xmm2
	mulsd	%xmm3, %xmm3
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	mulsd	%xmm0, %xmm1
	mulsd	.Lhalf(%rip), %xmm1
	addsd	48(%r14), %xmm1
	movsd	%xmm1, 32(%r15)

	movq	FPTR(%rbp), %r10
	movsd	TMP0(%rbp), %xmm5		/* nu */
	leaq	UAA(%rbp), %rcx
	leaq	UBA(%rbp), %rdx
	xorl	%eax, %eax
.Lviscloop:
	movsd	(%rcx,%rax,8), %xmm0
	subsd	(%rdx,%rax,8), %xmm0
	mulsd	%xmm5, %xmm0
	addsd	(%r10,%rax,8), %xmm0
	movsd	%xmm0, (%r10,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jl	.Lviscloop

/* ---------------- prevp = qp ; c++ ---------------- */
.Lshift:
	leaq	QPA(%rbp), %rax
	leaq	PREVP(%rbp), %rcx
	movsd	0(%rax), %xmm0
	movsd	%xmm0, 0(%rcx)
	movsd	8(%rax), %xmm0
	movsd	%xmm0, 8(%rcx)
	movsd	16(%rax), %xmm0
	movsd	%xmm0, 16(%rcx)
	movsd	24(%rax), %xmm0
	movsd	%xmm0, 24(%rcx)
	movsd	32(%rax), %xmm0
	movsd	%xmm0, 32(%rcx)
	movsd	40(%rax), %xmm0
	movsd	%xmm0, 40(%rcx)
	movsd	48(%rax), %xmm0
	movsd	%xmm0, 48(%rcx)

	incq	CVAR(%rbp)
	jmp	.Lcloop

.Ldone:
	movq	%rbp, %rsp
	popq	%rbp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	ni_faceflux, .-ni_faceflux

/* ---------------- constants ---------------- */
	.section .rodata
	.align	16
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	16
.Lsignbit:
	.quad	0x8000000000000000
	.quad	0x8000000000000000
	.align	8
.Lone:		.double 1.0
.Lhalf:		.double 0.5
.Ltwo:		.double 2.0
.Lthree:	.double 3.0
.Lfour:		.double 4.0
.Lfive:		.double 5.0
.Lsix:		.double 6.0
.Lsev:		.double 7.0
.Lelv:		.double 11.0
.Lquart:	.double 0.25
.L1312:		.double 1.0833333333333333333333333333
.Lc85:		.double 0.85
.Lc75:		.double 0.75
.Lc010:		.double 0.10
.Lc050:		.double 0.50
.Lp1:		.double 0.1
.Lp3:		.double 0.3
.Lp6:		.double 0.6
.Le99:		.double 1e-99
.Le36:		.double 1e-36

	.section	.note.GNU-stack,"",@progbits
