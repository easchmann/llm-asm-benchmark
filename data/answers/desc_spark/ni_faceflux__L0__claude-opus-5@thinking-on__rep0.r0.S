/* ni_faceflux: WENO reconstruction + HLL/HLLC Riemann flux, x86-64 SysV */

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

/* ---- frame layout (offsets from %rbp) ---- */
	.set	PREVP,   -112		/* 7 doubles */
	.set	QMA,     -176		/* 7 doubles */
	.set	QPA,     -240		/* 7 doubles */
	.set	ULA,     -288		/* 5 doubles */
	.set	URA,     -336		/* 5 doubles */
	.set	FLA,     -384		/* 5 doubles */
	.set	FRA,     -432		/* 5 doubles */
	.set	USA,     -480		/* 5 doubles */
	.set	TINYV,   -488
	.set	SMALLD,  -496
	.set	SMALLP,  -504
	.set	CVISCV,  -512
	.set	NN,      -520
	.set	QBASE,   -528
	.set	SHOCKP,  -536
	.set	HYBRIDV, -544
	.set	FLUXP,   -552
	.set	FFLAT,   -568
	.set	HLLV,    -576
	.set	T0,      -584
	.set	T1,      -592
	.set	CRE,     -688		/* 6 doubles */

ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$704, %rsp

	movsd	%xmm0, TINYV(%rbp)
	movsd	%xmm1, SMALLD(%rbp)
	movsd	%xmm2, SMALLP(%rbp)
	movsd	%xmm3, CVISCV(%rbp)
	movq	%rdi, NN(%rbp)
	movq	%rdx, SHOCKP(%rbp)
	movq	%rcx, HYBRIDV(%rbp)
	movq	%r8, FLUXP(%rbp)

	leaq	168(%rsi), %r12		/* &Q(0,0) */
	movq	%r12, QBASE(%rbp)
	leaq	-56(%r12), %rbx		/* pc = &Q(c,0), c = -1 */
	movq	$-1, %r13		/* c */

/* ===================== main loop ===================== */
.Lloop:
	call	.Lflat			/* xmm0 = flattening(q,c) */
	call	.Lrecon			/* fills qm, qp */

	testq	%r13, %r13
	js	.Lafterflux

	movq	FLUXP(%rbp), %r15
	leaq	(%r13,%r13,4), %rax
	leaq	(%r15,%rax,8), %r15	/* F = flux + 5*c */

	/* hll = hybrid && (shock[c] || shock[c+1]) */
	xorl	%eax, %eax
	cmpq	$0, HYBRIDV(%rbp)
	je	.Lsethll
	movq	SHOCKP(%rbp), %rcx
	movq	(%rcx,%r13,8), %rdx
	orq	8(%rcx,%r13,8), %rdx
	setne	%al
.Lsethll:
	movq	%rax, HLLV(%rbp)

/* ---------------- riemann(prevp, qm, hll, tiny, F) ---------------- */
	movsd	PREVP+0(%rbp), %xmm0
	minsd	QMA+0(%rbp), %xmm0
	minsd	PREVP+32(%rbp), %xmm0
	minsd	QMA+32(%rbp), %xmm0
	comisd	TINYV(%rbp), %xmm0
	jb	.Lrzero

	movsd	PREVP+40(%rbp), %xmm1
	mulsd	PREVP+32(%rbp), %xmm1
	divsd	PREVP+0(%rbp), %xmm1
	sqrtsd	%xmm1, %xmm1		/* al */
	movsd	QMA+40(%rbp), %xmm2
	mulsd	QMA+32(%rbp), %xmm2
	divsd	QMA+0(%rbp), %xmm2
	sqrtsd	%xmm2, %xmm2		/* ar */

	movsd	PREVP+8(%rbp), %xmm3
	subsd	%xmm1, %xmm3
	movsd	QMA+8(%rbp), %xmm4
	subsd	%xmm2, %xmm4
	minsd	%xmm4, %xmm3
	movsd	%xmm3, T0(%rbp)		/* sl */

	movsd	PREVP+8(%rbp), %xmm3
	addsd	%xmm1, %xmm3
	movsd	QMA+8(%rbp), %xmm4
	addsd	%xmm2, %xmm4
	maxsd	%xmm4, %xmm3
	movsd	%xmm3, T1(%rbp)		/* sr */

	leaq	PREVP(%rbp), %r10
	leaq	ULA(%rbp), %r11
	call	.Lcons
	leaq	QMA(%rbp), %r10
	leaq	URA(%rbp), %r11
	call	.Lcons
	leaq	PREVP(%rbp), %r10
	leaq	ULA(%rbp), %r11
	leaq	FLA(%rbp), %rax
	call	.Lphys
	leaq	QMA(%rbp), %r10
	leaq	URA(%rbp), %r11
	leaq	FRA(%rbp), %rax
	call	.Lphys

	cmpq	$0, HLLV(%rbp)
	je	.Lrexact

/* ---- HLL ---- */
	xorpd	%xmm7, %xmm7
	movsd	T0(%rbp), %xmm3
	comisd	%xmm7, %xmm3
	ja	.Lrcopyfl
	movsd	T1(%rbp), %xmm4
	comisd	%xmm7, %xmm4
	jb	.Lrcopyfr

	movsd	T0(%rbp), %xmm3		/* sl */
	movsd	T1(%rbp), %xmm4		/* sr */
	movapd	%xmm4, %xmm5
	mulsd	%xmm3, %xmm5		/* sr*sl */
	movapd	%xmm4, %xmm6
	subsd	%xmm3, %xmm6		/* sr-sl */
	xorl	%eax, %eax
.Lhllloop:
	movsd	FLA(%rbp,%rax), %xmm0
	mulsd	%xmm4, %xmm0
	movsd	FRA(%rbp,%rax), %xmm1
	mulsd	%xmm3, %xmm1
	subsd	%xmm1, %xmm0
	movsd	URA(%rbp,%rax), %xmm2
	subsd	ULA(%rbp,%rax), %xmm2
	mulsd	%xmm5, %xmm2
	addsd	%xmm2, %xmm0
	divsd	%xmm6, %xmm0
	movsd	%xmm0, (%r15,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jb	.Lhllloop
	jmp	.Lrdone

/* ---- exact (HLLC) ---- */
.Lrexact:
	xorpd	%xmm7, %xmm7
	movsd	T0(%rbp), %xmm3
	comisd	%xmm7, %xmm3
	jae	.Lrcopyfl
	movsd	T1(%rbp), %xmm4
	comisd	%xmm7, %xmm4
	jb	.Lrcopyfr

	movsd	T0(%rbp), %xmm3		/* sl */
	movsd	T1(%rbp), %xmm4		/* sr */
	movsd	PREVP+8(%rbp), %xmm0	/* L vx */
	movsd	QMA+8(%rbp), %xmm1	/* R vx */
	movapd	%xmm3, %xmm5
	subsd	%xmm0, %xmm5
	mulsd	PREVP+0(%rbp), %xmm5	/* lm */
	movapd	%xmm4, %xmm6
	subsd	%xmm1, %xmm6
	mulsd	QMA+0(%rbp), %xmm6	/* rm */

	movapd	%xmm6, %xmm2
	mulsd	%xmm1, %xmm2
	movapd	%xmm5, %xmm7
	mulsd	%xmm0, %xmm7
	subsd	%xmm7, %xmm2
	addsd	PREVP+32(%rbp), %xmm2
	subsd	QMA+32(%rbp), %xmm2
	movapd	%xmm6, %xmm7
	subsd	%xmm5, %xmm7
	divsd	%xmm7, %xmm2		/* contact */

	movapd	%xmm2, %xmm7
	subsd	%xmm0, %xmm7
	mulsd	%xmm5, %xmm7
	addsd	PREVP+32(%rbp), %xmm7	/* pstar */

	xorpd	%xmm8, %xmm8
	comisd	%xmm8, %xmm2
	jb	.Lhllcright

	/* left star state */
	movapd	%xmm7, %xmm9
	movapd	%xmm2, %xmm1
	movapd	%xmm3, %xmm0
	movapd	%xmm9, %xmm2
	leaq	PREVP(%rbp), %r10
	leaq	ULA(%rbp), %r11
	leaq	USA(%rbp), %rax
	call	.Lstar
	movsd	T0(%rbp), %xmm3
	xorl	%eax, %eax
.Lhllcll:
	movsd	USA(%rbp,%rax), %xmm0
	subsd	ULA(%rbp,%rax), %xmm0
	mulsd	%xmm3, %xmm0
	addsd	FLA(%rbp,%rax), %xmm0
	movsd	%xmm0, (%r15,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jb	.Lhllcll
	jmp	.Lrdone

.Lhllcright:
	movapd	%xmm7, %xmm9
	movapd	%xmm2, %xmm1
	movapd	%xmm4, %xmm0
	movapd	%xmm9, %xmm2
	leaq	QMA(%rbp), %r10
	leaq	URA(%rbp), %r11
	leaq	USA(%rbp), %rax
	call	.Lstar
	movsd	T1(%rbp), %xmm4
	xorl	%eax, %eax
.Lhllcrl:
	movsd	USA(%rbp,%rax), %xmm0
	subsd	URA(%rbp,%rax), %xmm0
	mulsd	%xmm4, %xmm0
	addsd	FRA(%rbp,%rax), %xmm0
	movsd	%xmm0, (%r15,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jb	.Lhllcrl
	jmp	.Lrdone

.Lrcopyfl:
	movsd	FLA+0(%rbp), %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	FLA+8(%rbp), %xmm0
	movsd	%xmm0, 8(%r15)
	movsd	FLA+16(%rbp), %xmm0
	movsd	%xmm0, 16(%r15)
	movsd	FLA+24(%rbp), %xmm0
	movsd	%xmm0, 24(%r15)
	movsd	FLA+32(%rbp), %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Lrdone

.Lrcopyfr:
	movsd	FRA+0(%rbp), %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	FRA+8(%rbp), %xmm0
	movsd	%xmm0, 8(%r15)
	movsd	FRA+16(%rbp), %xmm0
	movsd	%xmm0, 16(%r15)
	movsd	FRA+24(%rbp), %xmm0
	movsd	%xmm0, 24(%r15)
	movsd	FRA+32(%rbp), %xmm0
	movsd	%xmm0, 32(%r15)
	jmp	.Lrdone

.Lrzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r15)
	movsd	%xmm0, 8(%r15)
	movsd	%xmm0, 16(%r15)
	movsd	%xmm0, 24(%r15)
	movsd	%xmm0, 32(%r15)

/* ---------------- artificial viscosity ---------------- */
.Lrdone:
	movsd	CVISCV(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	je	.Lafterflux

	movsd	-48(%rbx), %xmm2	/* Q(c-1,VELX) */
	subsd	8(%rbx), %xmm2		/* d */
	maxsd	%xmm1, %xmm2
	mulsd	%xmm0, %xmm2		/* nu */
	movsd	%xmm2, T0(%rbp)

	leaq	-56(%rbx), %r10
	leaq	ULA(%rbp), %r11
	call	.Lcons
	movq	%rbx, %r10
	leaq	URA(%rbp), %r11
	call	.Lcons

	movsd	T0(%rbp), %xmm2
	xorl	%eax, %eax
.Lvloop:
	movsd	ULA(%rbp,%rax), %xmm0
	subsd	URA(%rbp,%rax), %xmm0
	mulsd	%xmm2, %xmm0
	addsd	(%r15,%rax), %xmm0
	movsd	%xmm0, (%r15,%rax)
	addq	$8, %rax
	cmpq	$40, %rax
	jb	.Lvloop

/* ---------------- prevp = qp ---------------- */
.Lafterflux:
	movupd	QPA+0(%rbp), %xmm0
	movupd	%xmm0, PREVP+0(%rbp)
	movupd	QPA+16(%rbp), %xmm0
	movupd	%xmm0, PREVP+16(%rbp)
	movupd	QPA+32(%rbp), %xmm0
	movupd	%xmm0, PREVP+32(%rbp)
	movsd	QPA+48(%rbp), %xmm0
	movsd	%xmm0, PREVP+48(%rbp)

	addq	$56, %rbx
	incq	%r13
	cmpq	NN(%rbp), %r13
	jle	.Lloop

	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	ni_faceflux, .-ni_faceflux

/* ===================== flattening ===================== */
/* in: %rbx = &Q(c,0)   out: %xmm0 = f */
.Lflat:
	movsd	88(%rbx), %xmm0
	subsd	-24(%rbx), %xmm0
	andpd	.Labsmask(%rip), %xmm0		/* dp */
	movsd	144(%rbx), %xmm1
	subsd	-80(%rbx), %xmm1
	andpd	.Labsmask(%rip), %xmm1		/* dp2 */
	maxsd	.Leps99(%rip), %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2			/* b */
	movsd	40(%rbx), %xmm3
	mulsd	32(%rbx), %xmm3
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4			/* z */
	movsd	.Lp85(%rip), %xmm5
	subsd	%xmm2, %xmm5
	divsd	.Lp10(%rip), %xmm5
	minsd	.Lone(%rip), %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm6, %xmm5			/* a */
	movsd	.Lone(%rip), %xmm0		/* f = 1 */
	movsd	64(%rbx), %xmm7
	comisd	8(%rbx), %xmm7
	jae	.Lflatend
	movsd	.Lp75(%rip), %xmm1
	subsd	%xmm4, %xmm1
	divsd	.Lp50(%rip), %xmm1
	minsd	.Lone(%rip), %xmm1		/* fz */
	movapd	%xmm5, %xmm0
	maxsd	%xmm1, %xmm0
.Lflatend:
	minsd	.Lone(%rip), %xmm0
	ret

/* ===================== reconstruct ===================== */
/* in: %rbx = &Q(c,0), %xmm0 = f ; out: qm, qp */
.Lrecon:
	movsd	%xmm0, FFLAT(%rbp)
	xorl	%r14d, %r14d
.Lreconloop:
	movsd	-112(%rbx,%r14), %xmm8		/* s0 */
	movsd	-56(%rbx,%r14), %xmm9		/* s1 */
	movsd	(%rbx,%r14), %xmm10		/* s2 */
	movsd	56(%rbx,%r14), %xmm11		/* s3 */
	movsd	112(%rbx,%r14), %xmm12		/* s4 */

	/* cp1 = (2 s0 - 7 s1 + 11 s2)/6 */
	movapd	%xmm8, %xmm0
	addsd	%xmm8, %xmm0
	movapd	%xmm9, %xmm1
	mulsd	.Lc7(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movapd	%xmm10, %xmm1
	mulsd	.Lc11(%rip), %xmm1
	addsd	%xmm1, %xmm0
	divsd	.Lc6(%rip), %xmm0
	movsd	%xmm0, CRE+0(%rbp)

	/* cp2 = (-s1 + 5 s2 + 2 s3)/6 */
	movapd	%xmm9, %xmm0
	xorpd	.Lsignmask(%rip), %xmm0
	movapd	%xmm10, %xmm1
	mulsd	.Lc5(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movapd	%xmm11, %xmm1
	addsd	%xmm11, %xmm1
	addsd	%xmm1, %xmm0
	divsd	.Lc6(%rip), %xmm0
	movsd	%xmm0, CRE+8(%rbp)

	/* cp3 = (2 s2 + 5 s3 - s4)/6 */
	movapd	%xmm10, %xmm0
	addsd	%xmm10, %xmm0
	movapd	%xmm11, %xmm1
	mulsd	.Lc5(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	%xmm12, %xmm0
	divsd	.Lc6(%rip), %xmm0
	movsd	%xmm0, CRE+16(%rbp)

	/* cm1 = (-s0 + 5 s1 + 2 s2)/6 */
	movapd	%xmm9, %xmm0
	mulsd	.Lc5(%rip), %xmm0
	subsd	%xmm8, %xmm0
	movapd	%xmm10, %xmm1
	addsd	%xmm10, %xmm1
	addsd	%xmm1, %xmm0
	divsd	.Lc6(%rip), %xmm0
	movsd	%xmm0, CRE+24(%rbp)

	/* cm2 = (2 s1 + 5 s2 - s3)/6 */
	movapd	%xmm9, %xmm0
	addsd	%xmm9, %xmm0
	movapd	%xmm10, %xmm1
	mulsd	.Lc5(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	%xmm11, %xmm0
	divsd	.Lc6(%rip), %xmm0
	movsd	%xmm0, CRE+32(%rbp)

	/* cm3 = (11 s2 - 7 s3 + 2 s4)/6 */
	movapd	%xmm10, %xmm0
	mulsd	.Lc11(%rip), %xmm0
	movapd	%xmm11, %xmm1
	mulsd	.Lc7(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movapd	%xmm12, %xmm1
	addsd	%xmm12, %xmm1
	addsd	%xmm1, %xmm0
	divsd	.Lc6(%rip), %xmm0
	movsd	%xmm0, CRE+40(%rbp)

	/* b1 */
	movapd	%xmm9, %xmm1
	addsd	%xmm9, %xmm1
	movapd	%xmm8, %xmm0
	subsd	%xmm1, %xmm0
	addsd	%xmm10, %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.Lc1312(%rip), %xmm0
	movapd	%xmm9, %xmm1
	mulsd	.Lc4(%rip), %xmm1
	movapd	%xmm8, %xmm2
	subsd	%xmm1, %xmm2
	movapd	%xmm10, %xmm3
	mulsd	.Lc3(%rip), %xmm3
	addsd	%xmm3, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	.Lp25(%rip), %xmm2
	addsd	%xmm2, %xmm0
	movapd	%xmm0, %xmm13

	/* b2 */
	movapd	%xmm10, %xmm1
	addsd	%xmm10, %xmm1
	movapd	%xmm9, %xmm0
	subsd	%xmm1, %xmm0
	addsd	%xmm11, %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.Lc1312(%rip), %xmm0
	movapd	%xmm9, %xmm2
	subsd	%xmm11, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	.Lp25(%rip), %xmm2
	addsd	%xmm2, %xmm0
	movapd	%xmm0, %xmm14

	/* b3 */
	movapd	%xmm11, %xmm1
	addsd	%xmm11, %xmm1
	movapd	%xmm10, %xmm0
	subsd	%xmm1, %xmm0
	addsd	%xmm12, %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.Lc1312(%rip), %xmm0
	movapd	%xmm10, %xmm2
	mulsd	.Lc3(%rip), %xmm2
	movapd	%xmm11, %xmm3
	mulsd	.Lc4(%rip), %xmm3
	subsd	%xmm3, %xmm2
	addsd	%xmm12, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	.Lp25(%rip), %xmm2
	addsd	%xmm2, %xmm0
	movapd	%xmm0, %xmm15

	/* tau and modified betas */
	movapd	%xmm13, %xmm0
	subsd	%xmm15, %xmm0
	andpd	.Labsmask(%rip), %xmm0		/* tau */

	movapd	%xmm13, %xmm1
	addsd	.Leps36(%rip), %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	.Lone(%rip), %xmm3
	addsd	%xmm2, %xmm3
	movapd	%xmm3, %xmm13

	movapd	%xmm14, %xmm1
	addsd	.Leps36(%rip), %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	.Lone(%rip), %xmm3
	addsd	%xmm2, %xmm3
	movapd	%xmm3, %xmm14

	movapd	%xmm15, %xmm1
	addsd	.Leps36(%rip), %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	movsd	.Lone(%rip), %xmm3
	addsd	%xmm2, %xmm3
	movapd	%xmm3, %xmm15

	/* up */
	movapd	%xmm13, %xmm0
	mulsd	.Lp1(%rip), %xmm0
	movapd	%xmm14, %xmm1
	mulsd	.Lp6(%rip), %xmm1
	movapd	%xmm15, %xmm2
	mulsd	.Lp3(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	divsd	%xmm3, %xmm0
	mulsd	CRE+0(%rbp), %xmm0
	divsd	%xmm3, %xmm1
	mulsd	CRE+8(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm3, %xmm2
	mulsd	CRE+16(%rbp), %xmm2
	addsd	%xmm2, %xmm0
	movapd	%xmm0, %xmm4

	/* um */
	movapd	%xmm13, %xmm0
	mulsd	.Lp3(%rip), %xmm0
	movapd	%xmm14, %xmm1
	mulsd	.Lp6(%rip), %xmm1
	movapd	%xmm15, %xmm2
	mulsd	.Lp1(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	divsd	%xmm3, %xmm0
	mulsd	CRE+24(%rbp), %xmm0
	divsd	%xmm3, %xmm1
	mulsd	CRE+32(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm3, %xmm2
	mulsd	CRE+40(%rbp), %xmm2
	addsd	%xmm2, %xmm0
	movapd	%xmm0, %xmm5

	/* flattening blend */
	movsd	FFLAT(%rbp), %xmm6
	movsd	.Lone(%rip), %xmm7
	subsd	%xmm6, %xmm7
	mulsd	%xmm10, %xmm7			/* (1-f)*s2 */
	mulsd	%xmm6, %xmm5
	addsd	%xmm7, %xmm5			/* um */
	mulsd	%xmm6, %xmm4
	addsd	%xmm7, %xmm4			/* up */

	/* monotonicity check */
	movapd	%xmm4, %xmm0
	subsd	%xmm10, %xmm0
	movapd	%xmm10, %xmm1
	subsd	%xmm5, %xmm1
	mulsd	%xmm1, %xmm0
	xorpd	%xmm2, %xmm2
	comisd	%xmm2, %xmm0
	ja	.Lreconkeep
	movapd	%xmm10, %xmm4
	movapd	%xmm10, %xmm5
.Lreconkeep:
	movsd	%xmm5, QMA(%rbp,%r14)
	movsd	%xmm4, QPA(%rbp,%r14)

	addq	$8, %r14
	cmpq	$56, %r14
	jb	.Lreconloop

	movsd	QMA+0(%rbp), %xmm0
	maxsd	SMALLD(%rbp), %xmm0
	movsd	%xmm0, QMA+0(%rbp)
	movsd	QMA+32(%rbp), %xmm0
	maxsd	SMALLP(%rbp), %xmm0
	movsd	%xmm0, QMA+32(%rbp)
	movsd	QPA+0(%rbp), %xmm0
	maxsd	SMALLD(%rbp), %xmm0
	movsd	%xmm0, QPA+0(%rbp)
	movsd	QPA+32(%rbp), %xmm0
	maxsd	SMALLP(%rbp), %xmm0
	movsd	%xmm0, QPA+32(%rbp)
	ret

/* ===================== cons ===================== */
/* in: %r10 = q, %r11 = u */
.Lcons:
	movsd	0(%r10), %xmm0
	movsd	%xmm0, 0(%r11)
	movsd	8(%r10), %xmm1
	movsd	16(%r10), %xmm2
	movsd	24(%r10), %xmm3
	movapd	%xmm0, %xmm4
	mulsd	%xmm1, %xmm4
	movsd	%xmm4, 8(%r11)
	movapd	%xmm0, %xmm4
	mulsd	%xmm2, %xmm4
	movsd	%xmm4, 16(%r11)
	movapd	%xmm0, %xmm4
	mulsd	%xmm3, %xmm4
	movsd	%xmm4, 24(%r11)
	movsd	.Lhalf(%rip), %xmm5
	mulsd	%xmm0, %xmm5
	mulsd	%xmm1, %xmm1
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm1
	mulsd	%xmm1, %xmm5
	addsd	48(%r10), %xmm5
	movsd	%xmm5, 32(%r11)
	ret

/* ===================== phys ===================== */
/* in: %r10 = q, %r11 = u, %rax = f */
.Lphys:
	movsd	8(%r10), %xmm7			/* un */
	movsd	0(%r11), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, 0(%rax)
	movsd	8(%r11), %xmm0
	mulsd	%xmm7, %xmm0
	addsd	32(%r10), %xmm0
	movsd	%xmm0, 8(%rax)
	movsd	16(%r11), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, 16(%rax)
	movsd	24(%r11), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, 24(%rax)
	movsd	32(%r11), %xmm0
	addsd	32(%r10), %xmm0
	mulsd	%xmm7, %xmm0
	movsd	%xmm0, 32(%rax)
	ret

/* ===================== star ===================== */
/* in: %r10 = q, %r11 = u, %rax = us,
       %xmm0 = bound, %xmm1 = contact, %xmm2 = pstar */
.Lstar:
	movsd	8(%r10), %xmm3			/* un */
	movapd	%xmm0, %xmm4
	subsd	%xmm3, %xmm4			/* numer */
	movapd	%xmm0, %xmm5
	subsd	%xmm1, %xmm5			/* denom */
	movsd	0(%r10), %xmm6
	mulsd	%xmm4, %xmm6
	divsd	%xmm5, %xmm6
	movsd	%xmm6, 0(%rax)
	movapd	%xmm6, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm7, 8(%rax)
	movsd	16(%r11), %xmm7
	mulsd	%xmm4, %xmm7
	divsd	%xmm5, %xmm7
	movsd	%xmm7, 16(%rax)
	movsd	24(%r11), %xmm7
	mulsd	%xmm4, %xmm7
	divsd	%xmm5, %xmm7
	movsd	%xmm7, 24(%rax)
	movsd	32(%r11), %xmm7
	mulsd	%xmm4, %xmm7
	movapd	%xmm2, %xmm8
	mulsd	%xmm1, %xmm8
	addsd	%xmm8, %xmm7
	movsd	32(%r10), %xmm8
	mulsd	%xmm3, %xmm8
	subsd	%xmm8, %xmm7
	divsd	%xmm5, %xmm7
	movsd	%xmm7, 32(%rax)
	ret

/* ===================== constants ===================== */
	.section	.rodata
	.align	16
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	16
.Lsignmask:
	.quad	0x8000000000000000
	.quad	0x8000000000000000
	.align	8
.Lone:		.double	1.0
.Lhalf:		.double	0.5
.Lp25:		.double	0.25
.Lp1:		.double	0.1
.Lp3:		.double	0.3
.Lp6:		.double	0.6
.Lp85:		.double	0.85
.Lp10:		.double	0.10
.Lp75:		.double	0.75
.Lp50:		.double	0.50
.Lc3:		.double	3.0
.Lc4:		.double	4.0
.Lc5:		.double	5.0
.Lc6:		.double	6.0
.Lc7:		.double	7.0
.Lc11:		.double	11.0
.Lc1312:	.quad	0x3ff1555555555555	/* 13.0/12.0 */
.Leps36:	.double	1e-36
.Leps99:	.double	1e-99
	.section	.note.GNU-stack,"",@progbits
