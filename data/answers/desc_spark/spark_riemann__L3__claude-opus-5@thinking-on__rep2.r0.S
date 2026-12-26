/* call-id: 715208 */
/* void spark_riemann(long n, const double *qm, const double *qp,
                      const long *shock, long hybrid, double tiny,
                      double *flux)
   rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux      */

	.section .rodata
	.align	8
.Lhalf:
	.double	0.5

	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

/* stack scratch offsets (from %rsp) */
	.set	FLO,  0			/* left  physical flux [5]  */
	.set	FRO,  40		/* right physical flux [5]  */
	.set	ULO,  80		/* left  conserved     [5]  */
	.set	URO,  120		/* right conserved     [5]  */
	.set	SLO,  160		/* SL                       */
	.set	SRO,  168		/* SR                       */
	.set	SMLO, 176		/* uL - aL                  */
	.set	SPLO, 184		/* uL + aL                  */
	.set	SMRO, 192		/* uR - aR                  */
	.set	SPRO, 200		/* uR + aR                  */

/* ------------------------------------------------------------------ */
/* build U, F and the two wave-speed candidates for one side          */
/* clobbers xmm0-xmm10 ; keeps xmm13/xmm15 intact                     */
/* ------------------------------------------------------------------ */
.macro	MKSTATE ptr, Uo, Fo, SMo, SPo
	movsd	(\ptr), %xmm0			/* rho   */
	movsd	8(\ptr), %xmm1			/* u     */
	movsd	16(\ptr), %xmm2			/* v     */
	movsd	24(\ptr), %xmm3			/* w     */
	movsd	32(\ptr), %xmm4			/* p     */
	movsd	40(\ptr), %xmm5			/* gamma */
	movsd	48(\ptr), %xmm6			/* eint  */

	movapd	%xmm5, %xmm7
	mulsd	%xmm4, %xmm7
	divsd	%xmm0, %xmm7
	sqrtsd	%xmm7, %xmm7			/* a = sqrt(g*p/rho) */

	movapd	%xmm1, %xmm8
	mulsd	%xmm1, %xmm8			/* u*u */
	movapd	%xmm2, %xmm9
	mulsd	%xmm2, %xmm9
	addsd	%xmm9, %xmm8
	movapd	%xmm3, %xmm9
	mulsd	%xmm3, %xmm9
	addsd	%xmm9, %xmm8			/* u^2+v^2+w^2 */
	mulsd	%xmm0, %xmm8
	mulsd	.Lhalf(%rip), %xmm8
	addsd	%xmm6, %xmm8			/* E */

	movapd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9			/* m = rho*u */

	/* conserved vector */
	movsd	%xmm0, \Uo+0(%rsp)
	movsd	%xmm9, \Uo+8(%rsp)
	movapd	%xmm0, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	%xmm10, \Uo+16(%rsp)
	movapd	%xmm0, %xmm10
	mulsd	%xmm3, %xmm10
	movsd	%xmm10, \Uo+24(%rsp)
	movsd	%xmm8, \Uo+32(%rsp)

	/* physical flux */
	movsd	%xmm9, \Fo+0(%rsp)
	movapd	%xmm9, %xmm10
	mulsd	%xmm1, %xmm10
	addsd	%xmm4, %xmm10
	movsd	%xmm10, \Fo+8(%rsp)
	movapd	%xmm9, %xmm10
	mulsd	%xmm2, %xmm10
	movsd	%xmm10, \Fo+16(%rsp)
	movapd	%xmm9, %xmm10
	mulsd	%xmm3, %xmm10
	movsd	%xmm10, \Fo+24(%rsp)
	movapd	%xmm8, %xmm10
	addsd	%xmm4, %xmm10
	mulsd	%xmm1, %xmm10
	movsd	%xmm10, \Fo+32(%rsp)

	/* wave speed candidates */
	movapd	%xmm1, %xmm10
	subsd	%xmm7, %xmm10
	movsd	%xmm10, \SMo(%rsp)
	addsd	%xmm7, %xmm1
	movsd	%xmm1, \SPo(%rsp)
.endm

/* ------------------------------------------------------------------ */
spark_riemann:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$408, %rsp

	movapd	%xmm0, %xmm15			/* tiny (kept in xmm15) */

	xor	%ebx, %ebx			/* f = 0 */
	mov	%rdx, %r10			/* left  state = qp + 56*f      */
	lea	56(%rsi), %r11			/* right state = qm + 56*(f+1)  */
	mov	%r9, %r12			/* flux  + 40*f */
	mov	%rcx, %r13			/* shock + 8*f  */

.Lloop:
	/* ---- small-value test: any rho or p below tiny -> zero flux ---- */
	movsd	(%r10), %xmm1
	comisd	%xmm15, %xmm1
	jb	.Lzero
	movsd	32(%r10), %xmm1
	comisd	%xmm15, %xmm1
	jb	.Lzero
	movsd	(%r11), %xmm1
	comisd	%xmm15, %xmm1
	jb	.Lzero
	movsd	32(%r11), %xmm1
	comisd	%xmm15, %xmm1
	jb	.Lzero

	/* ---- build both states ---- */
	MKSTATE	%r10, ULO, FLO, SMLO, SPLO
	MKSTATE	%r11, URO, FRO, SMRO, SPRO

	/* ---- Davis wave speeds ---- */
	movsd	SMLO(%rsp), %xmm0
	minsd	SMRO(%rsp), %xmm0		/* SL */
	movsd	SPLO(%rsp), %xmm1
	maxsd	SPRO(%rsp), %xmm1		/* SR */

	xorpd	%xmm2, %xmm2

	/* ---- hybrid / shock -> HLLE ? ---- */
	test	%r8, %r8
	je	.Lhllc
	mov	(%r13), %rax
	or	8(%r13), %rax
	je	.Lhllc

/* ------------------------- HLLE ------------------------- */
	comisd	%xmm2, %xmm0
	ja	.Lcopy_FL			/* SL > 0 */
	comisd	%xmm2, %xmm1
	jb	.Lcopy_FR			/* SR < 0 */

	movapd	%xmm1, %xmm2
	mulsd	%xmm0, %xmm2			/* SR*SL   */
	movapd	%xmm1, %xmm3
	subsd	%xmm0, %xmm3			/* SR-SL   */
	xor	%eax, %eax
.Lhlle_loop:
	movsd	FLO(%rsp,%rax,8), %xmm4
	mulsd	%xmm1, %xmm4			/* SR*FL   */
	movsd	FRO(%rsp,%rax,8), %xmm5
	mulsd	%xmm0, %xmm5			/* SL*FR   */
	subsd	%xmm5, %xmm4
	movsd	URO(%rsp,%rax,8), %xmm5
	subsd	ULO(%rsp,%rax,8), %xmm5		/* UR-UL   */
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, (%r12,%rax,8)
	add	$1, %rax
	cmp	$5, %rax
	jb	.Lhlle_loop
	jmp	.Lnext

/* ------------------------- HLLC ------------------------- */
.Lhllc:
	comisd	%xmm2, %xmm0
	jae	.Lcopy_FL			/* SL >= 0 */

	/* A = rhoL*(SL-uL) , B = rhoR*(SR-uR) */
	movsd	(%r10), %xmm4			/* rhoL */
	movsd	8(%r10), %xmm5			/* uL   */
	movapd	%xmm0, %xmm6
	subsd	%xmm5, %xmm6
	mulsd	%xmm4, %xmm6			/* A */
	movsd	(%r11), %xmm7			/* rhoR */
	movsd	8(%r11), %xmm8			/* uR   */
	movapd	%xmm1, %xmm9
	subsd	%xmm8, %xmm9
	mulsd	%xmm7, %xmm9			/* B */

	movapd	%xmm9, %xmm10
	mulsd	%xmm8, %xmm10			/* B*uR */
	movapd	%xmm6, %xmm11
	mulsd	%xmm5, %xmm11			/* A*uL */
	subsd	%xmm11, %xmm10
	addsd	32(%r10), %xmm10		/* + pL */
	subsd	32(%r11), %xmm10		/* - pR */
	movapd	%xmm9, %xmm11
	subsd	%xmm6, %xmm11			/* B - A */
	divsd	%xmm11, %xmm10			/* qs */

	movapd	%xmm10, %xmm12
	subsd	%xmm5, %xmm12
	mulsd	%xmm6, %xmm12
	addsd	32(%r10), %xmm12		/* ps */

	comisd	%xmm2, %xmm10
	jae	.Lstar_left			/* qs >= 0 */
	comisd	%xmm2, %xmm1
	jb	.Lcopy_FR			/* SR < 0  */

	mov	%r11, %r14			/* right side */
	movapd	%xmm1, %xmm13			/* S = SR */
	mov	$URO, %eax
	jmp	.Lstar
.Lstar_left:
	mov	%r10, %r14			/* left side */
	movapd	%xmm0, %xmm13			/* S = SL */
	mov	$ULO, %eax

.Lstar:
	lea	(%rsp,%rax), %r15		/* U base ; F base = -80(%r15) */

	movsd	8(%r14), %xmm3			/* u */
	movapd	%xmm13, %xmm4
	subsd	%xmm3, %xmm4			/* S-u  */
	movapd	%xmm13, %xmm5
	subsd	%xmm10, %xmm5			/* S-qs */
	divsd	%xmm5, %xmm4			/* r    */

	movapd	%xmm12, %xmm6
	mulsd	%xmm10, %xmm6			/* ps*qs */
	movsd	32(%r14), %xmm7
	mulsd	%xmm3, %xmm7			/* p*u   */
	subsd	%xmm7, %xmm6
	divsd	%xmm5, %xmm6			/* (ps*qs-p*u)/(S-qs) */

	/* mass */
	movsd	0(%r15), %xmm8
	movapd	%xmm8, %xmm9
	mulsd	%xmm4, %xmm9			/* star0 */
	movapd	%xmm9, %xmm11
	subsd	%xmm8, %xmm9
	mulsd	%xmm13, %xmm9
	addsd	-80(%r15), %xmm9
	movsd	%xmm9, 0(%r12)

	/* x-momentum */
	movapd	%xmm11, %xmm9
	mulsd	%xmm10, %xmm9			/* star1 = star0*qs */
	subsd	8(%r15), %xmm9
	mulsd	%xmm13, %xmm9
	addsd	-72(%r15), %xmm9
	movsd	%xmm9, 8(%r12)

	/* y-momentum */
	movsd	16(%r15), %xmm8
	movapd	%xmm8, %xmm9
	mulsd	%xmm4, %xmm9
	subsd	%xmm8, %xmm9
	mulsd	%xmm13, %xmm9
	addsd	-64(%r15), %xmm9
	movsd	%xmm9, 16(%r12)

	/* z-momentum */
	movsd	24(%r15), %xmm8
	movapd	%xmm8, %xmm9
	mulsd	%xmm4, %xmm9
	subsd	%xmm8, %xmm9
	mulsd	%xmm13, %xmm9
	addsd	-56(%r15), %xmm9
	movsd	%xmm9, 24(%r12)

	/* energy */
	movsd	32(%r15), %xmm8
	movapd	%xmm8, %xmm9
	mulsd	%xmm4, %xmm9
	addsd	%xmm6, %xmm9			/* star4 */
	subsd	%xmm8, %xmm9
	mulsd	%xmm13, %xmm9
	addsd	-48(%r15), %xmm9
	movsd	%xmm9, 32(%r12)
	jmp	.Lnext

/* ---------------------- simple outputs ---------------------- */
.Lcopy_FL:
	movupd	FLO(%rsp), %xmm0
	movupd	FLO+16(%rsp), %xmm1
	movsd	FLO+32(%rsp), %xmm2
	movupd	%xmm0, (%r12)
	movupd	%xmm1, 16(%r12)
	movsd	%xmm2, 32(%r12)
	jmp	.Lnext

.Lcopy_FR:
	movupd	FRO(%rsp), %xmm0
	movupd	FRO+16(%rsp), %xmm1
	movsd	FRO+32(%rsp), %xmm2
	movupd	%xmm0, (%r12)
	movupd	%xmm1, 16(%r12)
	movsd	%xmm2, 32(%r12)
	jmp	.Lnext

.Lzero:
	xorpd	%xmm0, %xmm0
	movupd	%xmm0, (%r12)
	movupd	%xmm0, 16(%r12)
	movsd	%xmm0, 32(%r12)

.Lnext:
	add	$56, %r10
	add	$56, %r11
	add	$40, %r12
	add	$8, %r13
	add	$1, %rbx
	cmp	%rdi, %rbx
	jle	.Lloop

	add	$408, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	spark_riemann, .-spark_riemann
	.section	.note.GNU-stack,"",@progbits
