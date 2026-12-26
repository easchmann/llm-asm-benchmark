/* ni_faceflux - x86-64 (SSE2) implementation
 *
 *  void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                   double tiny, double smalldens, double smallpres,
 *                   double cvisc, double *flux)
 *
 *  rdi = n, rsi = q, rdx = shock, rcx = hybrid, r8 = flux
 *  xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc
 */

	.equ	PREVP,  0		/* 7 doubles */
	.equ	QMB,    56		/* 7 doubles */
	.equ	QPB,    112		/* 7 doubles */
	.equ	ULB,    168		/* 5 doubles */
	.equ	URB,    208
	.equ	FLB,    248
	.equ	FRB,    288
	.equ	USB,    328
	.equ	UAB,    368
	.equ	UBB,    408
	.equ	STINY,  448
	.equ	SSDENS, 456
	.equ	SSPRES, 464
	.equ	SCVISC, 472
	.equ	SFVAL,  480
	.equ	CSB,    488		/* cp1,cp2,cp3,cm1,cm2,cm3 */
	.equ	SSL,    536
	.equ	SSR,    544
	.equ	SNU,    552
	.equ	FRAME,  568

/* ---------------- macros ---------------- */

/* cons(): state at \boff(\breg) -> conserved vector at \dst(%rsp) */
	.macro	CONSB breg, boff, dst
	movsd	\boff+0(\breg), %xmm0		/* dens */
	movsd	\boff+8(\breg), %xmm1		/* vx   */
	movsd	\boff+16(\breg), %xmm2		/* vy   */
	movsd	\boff+24(\breg), %xmm3		/* vz   */
	movsd	%xmm0, \dst+0(%rsp)
	movapd	%xmm0, %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm4, \dst+8(%rsp)
	movapd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm4
	movsd	%xmm4, \dst+16(%rsp)
	movapd	%xmm0, %xmm4
	mulsd	%xmm3, %xmm4
	movsd	%xmm4, \dst+24(%rsp)
	mulsd	%xmm1, %xmm1
	mulsd	%xmm2, %xmm2
	mulsd	%xmm3, %xmm3
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	mulsd	.LChalf(%rip), %xmm0
	mulsd	%xmm1, %xmm0
	addsd	\boff+48(\breg), %xmm0
	movsd	%xmm0, \dst+32(%rsp)
	.endm

/* phys(): state \qo(\qb), conserved \ub(%rsp) -> flux \fb(%rsp) */
	.macro	PHYSB qb, qo, ub, fb
	movsd	\qo+8(\qb), %xmm7		/* un   */
	movsd	\qo+32(\qb), %xmm6		/* pres */
	movsd	\ub+0(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, \fb+0(%rsp)
	movsd	\ub+8(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	%xmm6, %xmm0
	movsd	%xmm0, \fb+8(%rsp)
	movsd	\ub+16(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, \fb+16(%rsp)
	movsd	\ub+24(%rsp), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, \fb+24(%rsp)
	movsd	\ub+32(%rsp), %xmm0
	addsd	%xmm6, %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, \fb+32(%rsp)
	.endm

/* copy 5 doubles from \src(%rsp) to (%r14) */
	.macro	COPY5 src
	movsd	\src+0(%rsp), %xmm0
	movsd	\src+8(%rsp), %xmm1
	movsd	\src+16(%rsp), %xmm2
	movsd	\src+24(%rsp), %xmm3
	movsd	\src+32(%rsp), %xmm4
	movsd	%xmm0, 0(%r14)
	movsd	%xmm1, 8(%r14)
	movsd	%xmm2, 16(%r14)
	movsd	%xmm3, 24(%r14)
	movsd	%xmm4, 32(%r14)
	.endm

/* star() + F[v] = f[v] + bound*(us[v]-u[v])
 * in: xmm2 = contact, xmm5 = pstar, \bnd = bound                        */
	.macro	STARF qo, uo, fo, bnd
	movapd	\bnd, %xmm10
	subsd	\qo+8(%rsp), %xmm10		/* numer */
	movapd	\bnd, %xmm11
	subsd	%xmm2, %xmm11			/* denom */
	movsd	\qo+0(%rsp), %xmm0
	mulsd	%xmm10, %xmm0
	divsd	%xmm11, %xmm0			/* us0 */
	movsd	\uo+16(%rsp), %xmm1
	mulsd	%xmm10, %xmm1
	divsd	%xmm11, %xmm1			/* us2 */
	movsd	\uo+24(%rsp), %xmm3
	mulsd	%xmm10, %xmm3
	divsd	%xmm11, %xmm3			/* us3 */
	movapd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm4			/* us1 */
	movsd	\uo+32(%rsp), %xmm6
	mulsd	%xmm10, %xmm6
	movapd	%xmm5, %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm6
	movsd	\qo+32(%rsp), %xmm7
	mulsd	\qo+8(%rsp), %xmm7
	subsd	%xmm7, %xmm6
	divsd	%xmm11, %xmm6			/* us4 */
	subsd	\uo+0(%rsp), %xmm0
	mulsd	\bnd, %xmm0
	addsd	\fo+0(%rsp), %xmm0
	movsd	%xmm0, 0(%r14)
	subsd	\uo+8(%rsp), %xmm4
	mulsd	\bnd, %xmm4
	addsd	\fo+8(%rsp), %xmm4
	movsd	%xmm4, 8(%r14)
	subsd	\uo+16(%rsp), %xmm1
	mulsd	\bnd, %xmm1
	addsd	\fo+16(%rsp), %xmm1
	movsd	%xmm1, 16(%r14)
	subsd	\uo+24(%rsp), %xmm3
	mulsd	\bnd, %xmm3
	addsd	\fo+24(%rsp), %xmm3
	movsd	%xmm3, 24(%r14)
	subsd	\uo+32(%rsp), %xmm6
	mulsd	\bnd, %xmm6
	addsd	\fo+32(%rsp), %xmm6
	movsd	%xmm6, 32(%r14)
	.endm

/* ---------------- code ---------------- */

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$FRAME, %rsp

	movsd	%xmm0, STINY(%rsp)
	movsd	%xmm1, SSDENS(%rsp)
	movsd	%xmm2, SSPRES(%rsp)
	movsd	%xmm3, SCVISC(%rsp)

	movq	%rdi, %r13			/* n            */
	movq	%rdx, %r15			/* shock        */
	movq	%rcx, %rbp			/* hybrid       */
	movq	%r8, %r14			/* flux cursor  */
	leaq	112(%rsi), %rbx			/* &Q(-1,0)     */
	movq	$-1, %r12			/* c = -1       */

.Lloop:
/* ================= flattening(q,c) ================= */
	movsd	88(%rbx), %xmm0
	subsd	-24(%rbx), %xmm0		/* dp  */
	movsd	144(%rbx), %xmm1
	subsd	-80(%rbx), %xmm1		/* dp2 */
	andpd	.LCabs(%rip), %xmm0
	andpd	.LCabs(%rip), %xmm1
	movsd	.LC1em99(%rip), %xmm2
	maxsd	%xmm2, %xmm1
	movapd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3			/* b */
	movsd	40(%rbx), %xmm4
	mulsd	32(%rbx), %xmm4
	movapd	%xmm0, %xmm5
	divsd	%xmm4, %xmm5			/* z */
	movsd	.LCp85(%rip), %xmm6
	subsd	%xmm3, %xmm6
	divsd	.LCp10(%rip), %xmm6		/* a */
	movsd	.LCone(%rip), %xmm7
	minsd	%xmm7, %xmm6
	pxor	%xmm8, %xmm8
	maxsd	%xmm8, %xmm6
	movapd	%xmm7, %xmm9			/* f = 1.0 */
	movsd	64(%rbx), %xmm10
	comisd	8(%rbx), %xmm10
	jae	.Lnoflat
	movsd	.LCp75(%rip), %xmm12
	subsd	%xmm5, %xmm12
	divsd	.LCp50(%rip), %xmm12		/* fz */
	minsd	%xmm7, %xmm12
	movapd	%xmm6, %xmm9
	maxsd	%xmm12, %xmm9			/* f = max(a,fz) */
.Lnoflat:
	minsd	%xmm7, %xmm9
	movsd	%xmm9, SFVAL(%rsp)

/* ================= reconstruct ================= */
	xorl	%r8d, %r8d
.Lrecv:
	movsd	-112(%rbx,%r8), %xmm0		/* s0 */
	movsd	-56(%rbx,%r8), %xmm1		/* s1 */
	movsd	(%rbx,%r8), %xmm2		/* s2 */
	movsd	56(%rbx,%r8), %xmm3		/* s3 */
	movsd	112(%rbx,%r8), %xmm4		/* s4 */
	movsd	.LCtwo(%rip), %xmm13
	movsd	.LCfive(%rip), %xmm14
	movsd	.LCsix(%rip), %xmm15

	/* cp1 = (2 s0 - 7 s1 + 11 s2)/6 */
	movapd	%xmm0, %xmm5
	mulsd	%xmm13, %xmm5
	movapd	%xmm1, %xmm6
	mulsd	.LCseven(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	.LCeleven(%rip), %xmm6
	addsd	%xmm6, %xmm5
	divsd	%xmm15, %xmm5
	movsd	%xmm5, CSB+0(%rsp)
	/* cp2 = (-s1 + 5 s2 + 2 s3)/6 */
	movapd	%xmm2, %xmm5
	mulsd	%xmm14, %xmm5
	subsd	%xmm1, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	%xmm13, %xmm6
	addsd	%xmm6, %xmm5
	divsd	%xmm15, %xmm5
	movsd	%xmm5, CSB+8(%rsp)
	/* cp3 = (2 s2 + 5 s3 - s4)/6 */
	movapd	%xmm2, %xmm5
	mulsd	%xmm13, %xmm5
	movapd	%xmm3, %xmm6
	mulsd	%xmm14, %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm4, %xmm5
	divsd	%xmm15, %xmm5
	movsd	%xmm5, CSB+16(%rsp)
	/* cm1 = (-s0 + 5 s1 + 2 s2)/6 */
	movapd	%xmm1, %xmm5
	mulsd	%xmm14, %xmm5
	subsd	%xmm0, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	%xmm13, %xmm6
	addsd	%xmm6, %xmm5
	divsd	%xmm15, %xmm5
	movsd	%xmm5, CSB+24(%rsp)
	/* cm2 = (2 s1 + 5 s2 - s3)/6 */
	movapd	%xmm1, %xmm5
	mulsd	%xmm13, %xmm5
	movapd	%xmm2, %xmm6
	mulsd	%xmm14, %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm3, %xmm5
	divsd	%xmm15, %xmm5
	movsd	%xmm5, CSB+32(%rsp)
	/* cm3 = (11 s2 - 7 s3 + 2 s4)/6 */
	movapd	%xmm2, %xmm5
	mulsd	.LCeleven(%rip), %xmm5
	movapd	%xmm3, %xmm6
	mulsd	.LCseven(%rip), %xmm6
	subsd	%xmm6, %xmm5
	movapd	%xmm4, %xmm6
	mulsd	%xmm13, %xmm6
	addsd	%xmm6, %xmm5
	divsd	%xmm15, %xmm5
	movsd	%xmm5, CSB+40(%rsp)

	/* b1 */
	movapd	%xmm1, %xmm5
	mulsd	%xmm13, %xmm5
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm2, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.LC13d12(%rip), %xmm6
	movapd	%xmm1, %xmm5
	mulsd	.LCfour(%rip), %xmm5
	movapd	%xmm0, %xmm7
	subsd	%xmm5, %xmm7
	movapd	%xmm2, %xmm8
	mulsd	.LCthree(%rip), %xmm8
	addsd	%xmm8, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	.LCp25(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movapd	%xmm6, %xmm10
	/* b2 */
	movapd	%xmm2, %xmm5
	mulsd	%xmm13, %xmm5
	movapd	%xmm1, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.LC13d12(%rip), %xmm6
	movapd	%xmm1, %xmm7
	subsd	%xmm3, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	.LCp25(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movapd	%xmm6, %xmm11
	/* b3 */
	movapd	%xmm3, %xmm5
	mulsd	%xmm13, %xmm5
	movapd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6
	addsd	%xmm4, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.LC13d12(%rip), %xmm6
	movapd	%xmm2, %xmm7
	mulsd	.LCthree(%rip), %xmm7
	movapd	%xmm3, %xmm8
	mulsd	.LCfour(%rip), %xmm8
	subsd	%xmm8, %xmm7
	addsd	%xmm4, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	.LCp25(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movapd	%xmm6, %xmm12

	/* tau = |b1-b3| */
	movapd	%xmm10, %xmm5
	subsd	%xmm12, %xmm5
	andpd	.LCabs(%rip), %xmm5
	movsd	.LC1em36(%rip), %xmm6
	movsd	.LCone(%rip), %xmm7
	addsd	%xmm6, %xmm10
	movapd	%xmm5, %xmm8
	divsd	%xmm10, %xmm8
	addsd	%xmm7, %xmm8
	movapd	%xmm8, %xmm10
	addsd	%xmm6, %xmm11
	movapd	%xmm5, %xmm8
	divsd	%xmm11, %xmm8
	addsd	%xmm7, %xmm8
	movapd	%xmm8, %xmm11
	addsd	%xmm6, %xmm12
	movapd	%xmm5, %xmm8
	divsd	%xmm12, %xmm8
	addsd	%xmm7, %xmm8
	movapd	%xmm8, %xmm12

	/* up */
	movapd	%xmm10, %xmm5
	mulsd	.LCp1(%rip), %xmm5
	movapd	%xmm11, %xmm6
	mulsd	.LCp6(%rip), %xmm6
	movapd	%xmm12, %xmm7
	mulsd	.LCp3(%rip), %xmm7
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	divsd	%xmm8, %xmm5
	divsd	%xmm8, %xmm6
	divsd	%xmm8, %xmm7
	mulsd	CSB+0(%rsp), %xmm5
	mulsd	CSB+8(%rsp), %xmm6
	mulsd	CSB+16(%rsp), %xmm7
	addsd	%xmm6, %xmm5
	addsd	%xmm7, %xmm5
	movapd	%xmm5, %xmm9			/* up */
	/* um */
	movapd	%xmm10, %xmm5
	mulsd	.LCp3(%rip), %xmm5
	movapd	%xmm11, %xmm6
	mulsd	.LCp6(%rip), %xmm6
	movapd	%xmm12, %xmm7
	mulsd	.LCp1(%rip), %xmm7
	movapd	%xmm5, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm7, %xmm8
	divsd	%xmm8, %xmm5
	divsd	%xmm8, %xmm6
	divsd	%xmm8, %xmm7
	mulsd	CSB+24(%rsp), %xmm5
	mulsd	CSB+32(%rsp), %xmm6
	mulsd	CSB+40(%rsp), %xmm7
	addsd	%xmm6, %xmm5
	addsd	%xmm7, %xmm5			/* um */

	/* flattening blend */
	movsd	SFVAL(%rsp), %xmm13
	movsd	.LCone(%rip), %xmm14
	subsd	%xmm13, %xmm14
	movapd	%xmm2, %xmm15
	mulsd	%xmm14, %xmm15
	mulsd	%xmm13, %xmm5
	addsd	%xmm15, %xmm5			/* um */
	mulsd	%xmm13, %xmm9
	addsd	%xmm15, %xmm9			/* up */

	/* monotonicity */
	movapd	%xmm9, %xmm6
	subsd	%xmm2, %xmm6
	movapd	%xmm2, %xmm7
	subsd	%xmm5, %xmm7
	mulsd	%xmm7, %xmm6
	pxor	%xmm8, %xmm8
	comisd	%xmm8, %xmm6
	ja	.Lkeep
	movapd	%xmm2, %xmm5
	movapd	%xmm2, %xmm9
.Lkeep:
	movsd	%xmm5, QMB(%rsp,%r8)
	movsd	%xmm9, QPB(%rsp,%r8)
	addq	$8, %r8
	cmpq	$56, %r8
	jne	.Lrecv

	/* floors */
	movsd	SSDENS(%rsp), %xmm0
	movsd	SSPRES(%rsp), %xmm1
	movsd	QMB+0(%rsp), %xmm2
	maxsd	%xmm0, %xmm2
	movsd	%xmm2, QMB+0(%rsp)
	movsd	QMB+32(%rsp), %xmm2
	maxsd	%xmm1, %xmm2
	movsd	%xmm2, QMB+32(%rsp)
	movsd	QPB+0(%rsp), %xmm2
	maxsd	%xmm0, %xmm2
	movsd	%xmm2, QPB+0(%rsp)
	movsd	QPB+32(%rsp), %xmm2
	maxsd	%xmm1, %xmm2
	movsd	%xmm2, QPB+32(%rsp)

	testq	%r12, %r12
	js	.Lskipflux

/* ================= riemann(prevp, qm) ================= */
	xorl	%eax, %eax
	testq	%rbp, %rbp
	je	.Lhll0
	movq	(%r15,%r12,8), %rcx
	orq	8(%r15,%r12,8), %rcx
	je	.Lhll0
	movl	$1, %eax
.Lhll0:
	movsd	PREVP+0(%rsp), %xmm0
	minsd	QMB+0(%rsp), %xmm0
	minsd	PREVP+32(%rsp), %xmm0
	minsd	QMB+32(%rsp), %xmm0
	comisd	STINY(%rsp), %xmm0
	jae	.Lbig
	pxor	%xmm0, %xmm0
	movsd	%xmm0, 0(%r14)
	movsd	%xmm0, 8(%r14)
	movsd	%xmm0, 16(%r14)
	movsd	%xmm0, 24(%r14)
	movsd	%xmm0, 32(%r14)
	jmp	.Lvisc
.Lbig:
	movsd	PREVP+40(%rsp), %xmm0
	mulsd	PREVP+32(%rsp), %xmm0
	divsd	PREVP+0(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0			/* al */
	movsd	QMB+40(%rsp), %xmm1
	mulsd	QMB+32(%rsp), %xmm1
	divsd	QMB+0(%rsp), %xmm1
	sqrtsd	%xmm1, %xmm1			/* ar */
	movsd	PREVP+8(%rsp), %xmm2
	movsd	QMB+8(%rsp), %xmm3
	movapd	%xmm2, %xmm4
	subsd	%xmm0, %xmm4
	movapd	%xmm3, %xmm5
	subsd	%xmm1, %xmm5
	minsd	%xmm5, %xmm4			/* sl */
	movsd	%xmm4, SSL(%rsp)
	movapd	%xmm2, %xmm6
	addsd	%xmm0, %xmm6
	movapd	%xmm3, %xmm7
	addsd	%xmm1, %xmm7
	maxsd	%xmm7, %xmm6			/* sr */
	movsd	%xmm6, SSR(%rsp)

	CONSB	%rsp, PREVP, ULB
	CONSB	%rsp, QMB, URB
	PHYSB	%rsp, PREVP, ULB, FLB
	PHYSB	%rsp, QMB, URB, FRB

	testl	%eax, %eax
	jne	.Lhllpath
	movsd	SSL(%rsp), %xmm0
	pxor	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.LuseFL
	movsd	SSR(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jb	.LuseFR
	jmp	.Lhllc

.Lhllpath:
	movsd	SSL(%rsp), %xmm0
	pxor	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.LuseFL
	movsd	SSR(%rsp), %xmm0
	comisd	%xmm1, %xmm0
	jb	.LuseFR
	movsd	SSL(%rsp), %xmm8
	movsd	SSR(%rsp), %xmm9
	movapd	%xmm9, %xmm10
	mulsd	%xmm8, %xmm10			/* sr*sl  */
	movapd	%xmm9, %xmm11
	subsd	%xmm8, %xmm11			/* sr-sl  */
	xorl	%ecx, %ecx
.Lhllloop:
	movsd	FLB(%rsp,%rcx), %xmm0
	mulsd	%xmm9, %xmm0
	movsd	FRB(%rsp,%rcx), %xmm1
	mulsd	%xmm8, %xmm1
	subsd	%xmm1, %xmm0
	movsd	URB(%rsp,%rcx), %xmm2
	subsd	ULB(%rsp,%rcx), %xmm2
	mulsd	%xmm10, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm11, %xmm0
	movsd	%xmm0, (%r14,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.Lhllloop
	jmp	.Lvisc

.LuseFL:
	COPY5	FLB
	jmp	.Lvisc
.LuseFR:
	COPY5	FRB
	jmp	.Lvisc

.Lhllc:
	movsd	SSL(%rsp), %xmm8
	movsd	SSR(%rsp), %xmm9
	movapd	%xmm8, %xmm0
	subsd	PREVP+8(%rsp), %xmm0
	mulsd	PREVP+0(%rsp), %xmm0		/* lm */
	movapd	%xmm9, %xmm1
	subsd	QMB+8(%rsp), %xmm1
	mulsd	QMB+0(%rsp), %xmm1		/* rm */
	movapd	%xmm1, %xmm2
	mulsd	QMB+8(%rsp), %xmm2
	movapd	%xmm0, %xmm3
	mulsd	PREVP+8(%rsp), %xmm3
	subsd	%xmm3, %xmm2
	addsd	PREVP+32(%rsp), %xmm2
	subsd	QMB+32(%rsp), %xmm2
	movapd	%xmm1, %xmm4
	subsd	%xmm0, %xmm4
	divsd	%xmm4, %xmm2			/* contact */
	movapd	%xmm2, %xmm5
	subsd	PREVP+8(%rsp), %xmm5
	mulsd	%xmm0, %xmm5
	addsd	PREVP+32(%rsp), %xmm5		/* pstar */
	pxor	%xmm6, %xmm6
	comisd	%xmm6, %xmm2
	jb	.Lcneg
	STARF	PREVP, ULB, FLB, %xmm8
	jmp	.Lvisc
.Lcneg:
	STARF	QMB, URB, FRB, %xmm9

/* ================= artificial viscosity ================= */
.Lvisc:
	movsd	SCVISC(%rsp), %xmm0
	pxor	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	je	.Lnovisc
	movsd	-48(%rbx), %xmm3		/* Q(c-1,VELX) */
	subsd	8(%rbx), %xmm3			/* d */
	maxsd	%xmm1, %xmm3
	mulsd	%xmm3, %xmm0			/* nu */
	movsd	%xmm0, SNU(%rsp)
	CONSB	%rbx, -56, UAB
	CONSB	%rbx, 0, UBB
	movsd	SNU(%rsp), %xmm5
	xorl	%ecx, %ecx
.Lviscloop:
	movsd	UAB(%rsp,%rcx), %xmm0
	subsd	UBB(%rsp,%rcx), %xmm0
	mulsd	%xmm5, %xmm0
	addsd	(%r14,%rcx), %xmm0
	movsd	%xmm0, (%r14,%rcx)
	addq	$8, %rcx
	cmpq	$40, %rcx
	jne	.Lviscloop
.Lnovisc:
	addq	$40, %r14

.Lskipflux:
	/* prevp = qp */
	movupd	QPB+0(%rsp), %xmm0
	movupd	QPB+16(%rsp), %xmm1
	movupd	QPB+32(%rsp), %xmm2
	movsd	QPB+48(%rsp), %xmm3
	movupd	%xmm0, PREVP+0(%rsp)
	movupd	%xmm1, PREVP+16(%rsp)
	movupd	%xmm2, PREVP+32(%rsp)
	movsd	%xmm3, PREVP+48(%rsp)

	addq	$56, %rbx
	incq	%r12
	cmpq	%r13, %r12
	jle	.Lloop

	addq	$FRAME, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	ni_faceflux, .-ni_faceflux

/* ---------------- constants ---------------- */
	.section	.rodata
	.align	16
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.LCone:
	.quad	0x3ff0000000000000		/* 1.0      */
.LChalf:
	.quad	0x3fe0000000000000		/* 0.5      */
.LCtwo:
	.quad	0x4000000000000000		/* 2.0      */
.LCthree:
	.quad	0x4008000000000000		/* 3.0      */
.LCfour:
	.quad	0x4010000000000000		/* 4.0      */
.LCfive:
	.quad	0x4014000000000000		/* 5.0      */
.LCsix:
	.quad	0x4018000000000000		/* 6.0      */
.LCseven:
	.quad	0x401c000000000000		/* 7.0      */
.LCeleven:
	.quad	0x4026000000000000		/* 11.0     */
.LCp25:
	.quad	0x3fd0000000000000		/* 0.25     */
.LCp50:
	.quad	0x3fe0000000000000		/* 0.50     */
.LCp75:
	.quad	0x3fe8000000000000		/* 0.75     */
.LCp85:
	.quad	0x3feb333333333333		/* 0.85     */
.LCp10:
	.quad	0x3fb999999999999a		/* 0.10     */
.LCp1:
	.quad	0x3fb999999999999a		/* 0.1      */
.LCp3:
	.quad	0x3fd3333333333333		/* 0.3      */
.LCp6:
	.quad	0x3fe3333333333333		/* 0.6      */
.LC13d12:
	.quad	0x3ff1555555555555		/* 13.0/12  */
.LC1em36:
	.quad	0x38754484932d2e72		/* 1e-36    */
.LC1em99:
	.double	1e-99
