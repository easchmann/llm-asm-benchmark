/* spark_faceflux: WENO reconstruction + HLL/HLLC Riemann flux, x86-64 SSE2 */

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function

/* ---- stack frame layout (relative to %rbp which aliases %rsp) ---- */
	.equ	PREVP,   0        /* 7 doubles */
	.equ	QM,      56       /* 7 doubles */
	.equ	QP,      112      /* 7 doubles */
	.equ	ULo,     168      /* 5 doubles */
	.equ	URo,     208
	.equ	FLo,     248
	.equ	FRo,     288
	.equ	USo,     328
	.equ	S_TINY,  368
	.equ	S_SDENS, 376
	.equ	S_SPRES, 384
	.equ	S_CVISC, 392
	.equ	S_HYB,   400
	.equ	C13_12,  408
	.equ	C1_3,    416
	.equ	CM7_6,   424
	.equ	C11_6,   432
	.equ	CM1_6,   440
	.equ	C5_6,    448
	.equ	CDEN1,   456
	.equ	FRAME,   472

spark_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$FRAME, %rsp
	movq	%rsp, %rbp

	movq	%rdi, %r13			/* n */
	leaq	224(%rsi), %rbx			/* qbase = &Q(0,0) */
	movq	%rdx, %r14			/* shock */
	movq	%rcx, S_HYB(%rbp)		/* hybrid */
	movq	%r8, %r15			/* flux */
	movsd	%xmm0, S_TINY(%rbp)
	movsd	%xmm1, S_SDENS(%rbp)
	movsd	%xmm2, S_SPRES(%rbp)
	movsd	%xmm3, S_CVISC(%rbp)

	/* exactly-rounded rational constants */
	movsd	.LC13(%rip), %xmm4
	divsd	.LC12(%rip), %xmm4
	movsd	%xmm4, C13_12(%rbp)
	movsd	.LCtwo(%rip), %xmm4
	divsd	.LC6(%rip), %xmm4
	movsd	%xmm4, C1_3(%rbp)
	movsd	.LC7(%rip), %xmm4
	divsd	.LC6(%rip), %xmm4
	xorpd	.LCsign(%rip), %xmm4
	movsd	%xmm4, CM7_6(%rbp)
	movsd	.LC11(%rip), %xmm4
	divsd	.LC6(%rip), %xmm4
	movsd	%xmm4, C11_6(%rbp)
	movsd	.LCone(%rip), %xmm4
	divsd	.LC6(%rip), %xmm4
	xorpd	.LCsign(%rip), %xmm4
	movsd	%xmm4, CM1_6(%rbp)
	movsd	.LC5(%rip), %xmm4
	divsd	.LC6(%rip), %xmm4
	movsd	%xmm4, C5_6(%rbp)
	movsd	.LC085(%rip), %xmm4
	subsd	.LC075(%rip), %xmm4
	movsd	%xmm4, CDEN1(%rbp)

	movq	$-1, %r12			/* c */
.Lmain:
	call	.Lflat				/* xmm0 = flattening(q,c) */
	call	.Lrecon				/* fills QM, QP */
	testq	%r12, %r12
	js	.Lnoflux
	xorl	%ecx, %ecx
	cmpq	$0, S_HYB(%rbp)
	je	.Lhll0
	movq	(%r14,%r12,8), %rax
	orq	8(%r14,%r12,8), %rax
	setne	%cl
.Lhll0:
	leaq	PREVP(%rbp), %rsi
	leaq	QM(%rbp), %rdi
	imulq	$40, %r12, %rdx
	addq	%r15, %rdx
	call	.Lriem
	call	.Lvisc
.Lnoflux:
	movupd	QP(%rbp), %xmm0
	movupd	QP+16(%rbp), %xmm1
	movupd	QP+32(%rbp), %xmm2
	movsd	QP+48(%rbp), %xmm3
	movupd	%xmm0, PREVP(%rbp)
	movupd	%xmm1, PREVP+16(%rbp)
	movupd	%xmm2, PREVP+32(%rbp)
	movsd	%xmm3, PREVP+48(%rbp)
	incq	%r12
	cmpq	%r13, %r12
	jle	.Lmain

	addq	$FRAME, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

/* ================= flattening(q, c) -> xmm0 ================= */
.Lflat:
	imulq	$56, %r12, %rax
	addq	%rbx, %rax
	subq	$56, %rax			/* ptr for ii = c-1 */
	movsd	.LCone(%rip), %xmm7		/* m = 1.0 */
	movl	$3, %ecx
.Lflat1:
	movsd	88(%rax), %xmm0			/* Q(ii+1,PRES) */
	subsd	-24(%rax), %xmm0		/* - Q(ii-1,PRES) */
	andpd	.LCabs(%rip), %xmm0		/* ad */
	movsd	144(%rax), %xmm1		/* Q(ii+2,PRES) */
	subsd	-80(%rax), %xmm1		/* - Q(ii-2,PRES) */
	andpd	.LCabs(%rip), %xmm1		/* ad2 */
	maxsd	.LC1e99(%rip), %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2			/* beta */
	movsd	40(%rax), %xmm3			/* GAMC */
	mulsd	32(%rax), %xmm3			/* * PRES */
	movapd	%xmm0, %xmm4
	divsd	%xmm3, %xmm4			/* z */
	movsd	.LC085(%rip), %xmm5
	subsd	%xmm2, %xmm5
	divsd	CDEN1(%rbp), %xmm5		/* f */
	minsd	.LCone(%rip), %xmm5
	xorpd	%xmm6, %xmm6
	maxsd	%xmm6, %xmm5
	movsd	64(%rax), %xmm6			/* Q(ii+1,VELX) */
	comisd	-48(%rax), %xmm6		/* vs Q(ii-1,VELX) */
	jb	.Lflat2
	movsd	.LCone(%rip), %xmm5
	jmp	.Lflat3
.Lflat2:
	movsd	.LC075(%rip), %xmm6
	subsd	%xmm4, %xmm6
	divsd	.LChalf(%rip), %xmm6
	minsd	.LCone(%rip), %xmm6
	maxsd	%xmm6, %xmm5
.Lflat3:
	minsd	%xmm5, %xmm7
	addq	$56, %rax
	decl	%ecx
	jnz	.Lflat1
	movapd	%xmm7, %xmm0
	ret

/* ================= reconstruct(q, c, f) ================= */
.Lrecon:
	movapd	%xmm0, %xmm14			/* f */
	movsd	.LCone(%rip), %xmm15
	subsd	%xmm14, %xmm15			/* 1-f */
	imulq	$56, %r12, %rax
	addq	%rbx, %rax
	xorl	%ecx, %ecx
.Lrec1:
	movsd	-112(%rax,%rcx), %xmm0		/* s0 */
	movsd	-56(%rax,%rcx), %xmm1		/* s1 */
	movsd	(%rax,%rcx), %xmm2		/* s2 */
	movsd	56(%rax,%rcx), %xmm3		/* s3 */
	movsd	112(%rax,%rcx), %xmm4		/* s4 */
	/* b1 */
	movapd	%xmm1, %xmm8
	mulsd	.LCtwo(%rip), %xmm8
	movapd	%xmm0, %xmm5
	subsd	%xmm8, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	C13_12(%rbp), %xmm5
	movapd	%xmm1, %xmm8
	mulsd	.LCfour(%rip), %xmm8
	movapd	%xmm0, %xmm9
	subsd	%xmm8, %xmm9
	movapd	%xmm2, %xmm8
	mulsd	.LCthree(%rip), %xmm8
	addsd	%xmm8, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	.LCquarter(%rip), %xmm9
	addsd	%xmm9, %xmm5
	/* b2 */
	movapd	%xmm2, %xmm8
	mulsd	.LCtwo(%rip), %xmm8
	movapd	%xmm1, %xmm6
	subsd	%xmm8, %xmm6
	addsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	C13_12(%rbp), %xmm6
	movapd	%xmm1, %xmm9
	subsd	%xmm3, %xmm9
	mulsd	%xmm9, %xmm9
	mulsd	.LCquarter(%rip), %xmm9
	addsd	%xmm9, %xmm6
	/* b3 */
	movapd	%xmm3, %xmm8
	mulsd	.LCtwo(%rip), %xmm8
	movapd	%xmm2, %xmm7
	subsd	%xmm8, %xmm7
	addsd	%xmm4, %xmm7
	mulsd	%xmm7, %xmm7
	mulsd	C13_12(%rbp), %xmm7
	movapd	%xmm2, %xmm8
	mulsd	.LCthree(%rip), %xmm8
	movapd	%xmm3, %xmm9
	mulsd	.LCfour(%rip), %xmm9
	subsd	%xmm9, %xmm8
	addsd	%xmm4, %xmm8
	mulsd	%xmm8, %xmm8
	mulsd	.LCquarter(%rip), %xmm8
	addsd	%xmm8, %xmm7
	/* tau and weights */
	movapd	%xmm5, %xmm8
	subsd	%xmm7, %xmm8
	andpd	.LCabs(%rip), %xmm8		/* tau */
	addsd	.LC1e36(%rip), %xmm5
	movapd	%xmm8, %xmm9
	divsd	%xmm5, %xmm9
	movsd	.LCone(%rip), %xmm5
	addsd	%xmm9, %xmm5			/* b1 */
	addsd	.LC1e36(%rip), %xmm6
	movapd	%xmm8, %xmm9
	divsd	%xmm6, %xmm9
	movsd	.LCone(%rip), %xmm6
	addsd	%xmm9, %xmm6			/* b2 */
	addsd	.LC1e36(%rip), %xmm7
	movapd	%xmm8, %xmm9
	divsd	%xmm7, %xmm9
	movsd	.LCone(%rip), %xmm7
	addsd	%xmm9, %xmm7			/* b3 */
	/* ---- up ---- */
	movapd	%xmm5, %xmm8
	mulsd	.LC01(%rip), %xmm8
	movapd	%xmm6, %xmm9
	mulsd	.LC06(%rip), %xmm9
	movapd	%xmm7, %xmm10
	mulsd	.LC03(%rip), %xmm10
	movapd	%xmm8, %xmm11
	addsd	%xmm9, %xmm11
	addsd	%xmm10, %xmm11
	movsd	.LCone(%rip), %xmm12
	divsd	%xmm11, %xmm12			/* inv */
	mulsd	%xmm12, %xmm8
	mulsd	%xmm12, %xmm9
	mulsd	%xmm12, %xmm10
	movapd	%xmm0, %xmm11
	mulsd	C1_3(%rbp), %xmm11
	movapd	%xmm1, %xmm12
	mulsd	CM7_6(%rbp), %xmm12
	addsd	%xmm12, %xmm11
	movapd	%xmm2, %xmm12
	mulsd	C11_6(%rbp), %xmm12
	addsd	%xmm12, %xmm11
	mulsd	%xmm8, %xmm11
	movapd	%xmm1, %xmm12
	mulsd	CM1_6(%rbp), %xmm12
	movapd	%xmm2, %xmm13
	mulsd	C5_6(%rbp), %xmm13
	addsd	%xmm13, %xmm12
	movapd	%xmm3, %xmm13
	mulsd	C1_3(%rbp), %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%xmm9, %xmm12
	addsd	%xmm12, %xmm11
	movapd	%xmm2, %xmm12
	mulsd	C1_3(%rbp), %xmm12
	movapd	%xmm3, %xmm13
	mulsd	C5_6(%rbp), %xmm13
	addsd	%xmm13, %xmm12
	movapd	%xmm4, %xmm13
	mulsd	CM1_6(%rbp), %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%xmm10, %xmm12
	addsd	%xmm12, %xmm11
	mulsd	%xmm14, %xmm11
	movapd	%xmm2, %xmm12
	mulsd	%xmm15, %xmm12
	addsd	%xmm12, %xmm11
	movapd	%xmm11, %xmm8			/* up */
	/* ---- um ---- */
	movapd	%xmm5, %xmm9
	mulsd	.LC03(%rip), %xmm9
	movapd	%xmm6, %xmm10
	mulsd	.LC06(%rip), %xmm10
	movapd	%xmm7, %xmm11
	mulsd	.LC01(%rip), %xmm11
	movapd	%xmm9, %xmm12
	addsd	%xmm10, %xmm12
	addsd	%xmm11, %xmm12
	movsd	.LCone(%rip), %xmm13
	divsd	%xmm12, %xmm13			/* inv */
	mulsd	%xmm13, %xmm9
	mulsd	%xmm13, %xmm10
	mulsd	%xmm13, %xmm11
	movapd	%xmm0, %xmm12
	mulsd	CM1_6(%rbp), %xmm12
	movapd	%xmm1, %xmm13
	mulsd	C5_6(%rbp), %xmm13
	addsd	%xmm13, %xmm12
	movapd	%xmm2, %xmm13
	mulsd	C1_3(%rbp), %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%xmm9, %xmm12
	movapd	%xmm12, %xmm9
	movapd	%xmm1, %xmm12
	mulsd	C1_3(%rbp), %xmm12
	movapd	%xmm2, %xmm13
	mulsd	C5_6(%rbp), %xmm13
	addsd	%xmm13, %xmm12
	movapd	%xmm3, %xmm13
	mulsd	CM1_6(%rbp), %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%xmm10, %xmm12
	addsd	%xmm12, %xmm9
	movapd	%xmm2, %xmm12
	mulsd	C11_6(%rbp), %xmm12
	movapd	%xmm3, %xmm13
	mulsd	CM7_6(%rbp), %xmm13
	addsd	%xmm13, %xmm12
	movapd	%xmm4, %xmm13
	mulsd	C1_3(%rbp), %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%xmm11, %xmm12
	addsd	%xmm12, %xmm9
	mulsd	%xmm14, %xmm9
	movapd	%xmm2, %xmm12
	mulsd	%xmm15, %xmm12
	addsd	%xmm12, %xmm9			/* um */
	/* monotonicity */
	movapd	%xmm8, %xmm10
	subsd	%xmm2, %xmm10
	movapd	%xmm2, %xmm11
	subsd	%xmm9, %xmm11
	mulsd	%xmm11, %xmm10
	xorpd	%xmm12, %xmm12
	comisd	%xmm12, %xmm10
	ja	.Lrec2
	movapd	%xmm2, %xmm8
	movapd	%xmm2, %xmm9
.Lrec2:
	movsd	%xmm8, QP(%rbp,%rcx)
	movsd	%xmm9, QM(%rbp,%rcx)
	addq	$8, %rcx
	cmpq	$48, %rcx
	jle	.Lrec1
	/* floors */
	movsd	S_SDENS(%rbp), %xmm0
	movsd	S_SPRES(%rbp), %xmm1
	movsd	QP(%rbp), %xmm2
	maxsd	%xmm0, %xmm2
	movsd	%xmm2, QP(%rbp)
	movsd	QP+32(%rbp), %xmm2
	maxsd	%xmm1, %xmm2
	movsd	%xmm2, QP+32(%rbp)
	movsd	QM(%rbp), %xmm2
	maxsd	%xmm0, %xmm2
	movsd	%xmm2, QM(%rbp)
	movsd	QM+32(%rbp), %xmm2
	maxsd	%xmm1, %xmm2
	movsd	%xmm2, QM+32(%rbp)
	ret

/* ============ riemann(L=rsi, R=rdi, hll=ecx, F=rdx) ============ */
.Lriem:
	movsd	S_TINY(%rbp), %xmm13
	movsd	(%rsi), %xmm0			/* rL */
	movsd	8(%rsi), %xmm1			/* uL */
	movsd	32(%rsi), %xmm2			/* pL */
	movsd	(%rdi), %xmm3			/* rR */
	movsd	8(%rdi), %xmm4			/* uR */
	movsd	32(%rdi), %xmm5			/* pR */
	xorpd	%xmm6, %xmm6
	comisd	%xmm13, %xmm0
	jae	.Lrm1
	comisd	%xmm6, %xmm0
	ja	.Lrmzero
.Lrm1:
	comisd	%xmm13, %xmm3
	jae	.Lrm2
	comisd	%xmm6, %xmm3
	ja	.Lrmzero
.Lrm2:
	comisd	%xmm13, %xmm2
	jae	.Lrm3
	comisd	%xmm6, %xmm2
	ja	.Lrmzero
.Lrm3:
	comisd	%xmm13, %xmm5
	jae	.Lrm4
	comisd	%xmm6, %xmm5
	ja	.Lrmzero
.Lrm4:
	movsd	40(%rsi), %xmm6
	mulsd	%xmm2, %xmm6
	divsd	%xmm0, %xmm6
	sqrtsd	%xmm6, %xmm6			/* cL */
	movsd	40(%rdi), %xmm7
	mulsd	%xmm5, %xmm7
	divsd	%xmm3, %xmm7
	sqrtsd	%xmm7, %xmm7			/* cR */
	movapd	%xmm1, %xmm14
	subsd	%xmm6, %xmm14
	movapd	%xmm4, %xmm8
	subsd	%xmm7, %xmm8
	minsd	%xmm8, %xmm14			/* SL */
	movapd	%xmm1, %xmm15
	addsd	%xmm6, %xmm15
	movapd	%xmm4, %xmm8
	addsd	%xmm7, %xmm8
	maxsd	%xmm8, %xmm15			/* SR */
	/* UL */
	movsd	8(%rsi), %xmm6
	mulsd	%xmm6, %xmm6
	movsd	16(%rsi), %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	movsd	24(%rsi), %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6			/* u2L */
	movsd	%xmm0, ULo(%rbp)
	movapd	%xmm0, %xmm7
	mulsd	8(%rsi), %xmm7
	movsd	%xmm7, ULo+8(%rbp)
	movapd	%xmm0, %xmm7
	mulsd	16(%rsi), %xmm7
	movsd	%xmm7, ULo+16(%rbp)
	movapd	%xmm0, %xmm7
	mulsd	24(%rsi), %xmm7
	movsd	%xmm7, ULo+24(%rbp)
	movsd	.LChalf(%rip), %xmm7
	mulsd	%xmm0, %xmm7
	mulsd	%xmm6, %xmm7
	addsd	48(%rsi), %xmm7
	movsd	%xmm7, ULo+32(%rbp)
	/* UR */
	movsd	8(%rdi), %xmm6
	mulsd	%xmm6, %xmm6
	movsd	16(%rdi), %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6
	movsd	24(%rdi), %xmm7
	mulsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm6			/* u2R */
	movsd	%xmm3, URo(%rbp)
	movapd	%xmm3, %xmm7
	mulsd	8(%rdi), %xmm7
	movsd	%xmm7, URo+8(%rbp)
	movapd	%xmm3, %xmm7
	mulsd	16(%rdi), %xmm7
	movsd	%xmm7, URo+16(%rbp)
	movapd	%xmm3, %xmm7
	mulsd	24(%rdi), %xmm7
	movsd	%xmm7, URo+24(%rbp)
	movsd	.LChalf(%rip), %xmm7
	mulsd	%xmm3, %xmm7
	mulsd	%xmm6, %xmm7
	addsd	48(%rdi), %xmm7
	movsd	%xmm7, URo+32(%rbp)
	/* FL */
	movapd	%xmm0, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, FLo(%rbp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm1, %xmm7
	addsd	%xmm2, %xmm7
	movsd	%xmm7, FLo+8(%rbp)
	movapd	%xmm6, %xmm7
	mulsd	16(%rsi), %xmm7
	movsd	%xmm7, FLo+16(%rbp)
	movapd	%xmm6, %xmm7
	mulsd	24(%rsi), %xmm7
	movsd	%xmm7, FLo+24(%rbp)
	movsd	ULo+32(%rbp), %xmm7
	addsd	%xmm2, %xmm7
	mulsd	%xmm1, %xmm7
	movsd	%xmm7, FLo+32(%rbp)
	/* FR */
	movapd	%xmm3, %xmm6
	mulsd	%xmm4, %xmm6
	movsd	%xmm6, FRo(%rbp)
	movapd	%xmm6, %xmm7
	mulsd	%xmm4, %xmm7
	addsd	%xmm5, %xmm7
	movsd	%xmm7, FRo+8(%rbp)
	movapd	%xmm6, %xmm7
	mulsd	16(%rdi), %xmm7
	movsd	%xmm7, FRo+16(%rbp)
	movapd	%xmm6, %xmm7
	mulsd	24(%rdi), %xmm7
	movsd	%xmm7, FRo+24(%rbp)
	movsd	URo+32(%rbp), %xmm7
	addsd	%xmm5, %xmm7
	mulsd	%xmm4, %xmm7
	movsd	%xmm7, FRo+32(%rbp)

	testl	%ecx, %ecx
	je	.Lhllc
	/* ---------------- HLL ---------------- */
	xorpd	%xmm6, %xmm6
	comisd	%xmm6, %xmm14
	ja	.LcopyFL
	comisd	%xmm6, %xmm15
	jb	.LcopyFR
	movapd	%xmm15, %xmm12
	subsd	%xmm14, %xmm12			/* SR-SL */
	movapd	%xmm15, %xmm11
	mulsd	%xmm14, %xmm11			/* SR*SL */
	xorl	%eax, %eax
.Lhllloop:
	movsd	FLo(%rbp,%rax,8), %xmm6
	mulsd	%xmm15, %xmm6
	movsd	FRo(%rbp,%rax,8), %xmm7
	mulsd	%xmm14, %xmm7
	subsd	%xmm7, %xmm6
	movsd	URo(%rbp,%rax,8), %xmm7
	subsd	ULo(%rbp,%rax,8), %xmm7
	mulsd	%xmm11, %xmm7
	addsd	%xmm7, %xmm6
	divsd	%xmm12, %xmm6
	movsd	%xmm6, (%rdx,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jne	.Lhllloop
	ret

	/* ---------------- HLLC ---------------- */
.Lhllc:
	xorpd	%xmm6, %xmm6
	comisd	%xmm6, %xmm14
	jae	.LcopyFL
	movapd	%xmm15, %xmm9
	subsd	%xmm4, %xmm9			/* nR */
	movapd	%xmm14, %xmm7
	subsd	%xmm1, %xmm7			/* nL */
	movapd	%xmm3, %xmm6
	mulsd	%xmm4, %xmm6
	mulsd	%xmm9, %xmm6
	movapd	%xmm0, %xmm13
	mulsd	%xmm1, %xmm13
	mulsd	%xmm7, %xmm13
	subsd	%xmm13, %xmm6
	addsd	%xmm2, %xmm6
	subsd	%xmm5, %xmm6			/* numerator */
	movapd	%xmm3, %xmm8
	mulsd	%xmm9, %xmm8
	movapd	%xmm0, %xmm13
	mulsd	%xmm7, %xmm13
	subsd	%xmm13, %xmm8			/* denominator */
	divsd	%xmm8, %xmm6
	movapd	%xmm6, %xmm8			/* qs */
	movapd	%xmm14, %xmm10
	subsd	%xmm8, %xmm10			/* dL */
	movapd	%xmm15, %xmm11
	subsd	%xmm8, %xmm11			/* dR */
	movapd	%xmm0, %xmm12
	mulsd	%xmm7, %xmm12
	movapd	%xmm8, %xmm13
	subsd	%xmm1, %xmm13
	mulsd	%xmm13, %xmm12
	addsd	%xmm2, %xmm12			/* ps */
	xorpd	%xmm13, %xmm13
	comisd	%xmm13, %xmm8
	jae	.LhllcL
	comisd	%xmm13, %xmm15
	jae	.LhllcR
	jmp	.LcopyFR
.LhllcL:
	leaq	ULo(%rbp), %rsi
	leaq	FLo(%rbp), %rdi
	movapd	%xmm14, %xmm13
	jmp	.LhllcUS
.LhllcR:
	leaq	URo(%rbp), %rsi
	leaq	FRo(%rbp), %rdi
	movapd	%xmm9, %xmm7			/* n = nR */
	movapd	%xmm11, %xmm10			/* d = dR */
	movapd	%xmm5, %xmm2			/* p = pR */
	movapd	%xmm4, %xmm1			/* u = uR */
	movapd	%xmm15, %xmm13			/* S = SR */
.LhllcUS:
	movsd	(%rsi), %xmm6
	mulsd	%xmm7, %xmm6
	divsd	%xmm10, %xmm6
	movsd	%xmm6, USo(%rbp)
	mulsd	%xmm8, %xmm6
	movsd	%xmm6, USo+8(%rbp)
	movsd	16(%rsi), %xmm6
	mulsd	%xmm7, %xmm6
	divsd	%xmm10, %xmm6
	movsd	%xmm6, USo+16(%rbp)
	movsd	24(%rsi), %xmm6
	mulsd	%xmm7, %xmm6
	divsd	%xmm10, %xmm6
	movsd	%xmm6, USo+24(%rbp)
	movsd	32(%rsi), %xmm6
	mulsd	%xmm7, %xmm6
	divsd	%xmm10, %xmm6
	mulsd	%xmm8, %xmm12			/* ps*qs */
	movapd	%xmm2, %xmm0
	mulsd	%xmm1, %xmm0			/* p*u */
	subsd	%xmm0, %xmm12
	divsd	%xmm10, %xmm12
	addsd	%xmm12, %xmm6
	movsd	%xmm6, USo+32(%rbp)
	xorl	%eax, %eax
.LhllcFin:
	movsd	USo(%rbp,%rax,8), %xmm6
	subsd	(%rsi,%rax,8), %xmm6
	mulsd	%xmm13, %xmm6
	addsd	(%rdi,%rax,8), %xmm6
	movsd	%xmm6, (%rdx,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jne	.LhllcFin
	ret

.LcopyFL:
	leaq	FLo(%rbp), %rsi
	jmp	.Lcopy5
.LcopyFR:
	leaq	FRo(%rbp), %rsi
.Lcopy5:
	xorl	%eax, %eax
.Lcopy5l:
	movsd	(%rsi,%rax,8), %xmm6
	movsd	%xmm6, (%rdx,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jne	.Lcopy5l
	ret

.Lrmzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%rdx)
	movsd	%xmm0, 8(%rdx)
	movsd	%xmm0, 16(%rdx)
	movsd	%xmm0, 24(%rdx)
	movsd	%xmm0, 32(%rdx)
	ret

/* ============ artificial viscosity for face c ============ */
.Lvisc:
	imulq	$56, %r12, %rax
	addq	%rbx, %rax
	movq	%rax, %rsi			/* b = &Q(c,0) */
	leaq	-56(%rax), %rdi			/* a = &Q(c-1,0) */
	imulq	$40, %r12, %rdx
	addq	%r15, %rdx			/* F */
	movsd	8(%rsi), %xmm0
	subsd	8(%rdi), %xmm0
	xorpd	.LCsign(%rip), %xmm0		/* d */
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	mulsd	S_CVISC(%rbp), %xmm0		/* avisc */
	/* ea */
	movsd	8(%rdi), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	16(%rdi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	24(%rdi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	(%rdi), %xmm2
	mulsd	.LChalf(%rip), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	48(%rdi), %xmm2			/* ea */
	/* eb */
	movsd	8(%rsi), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	16(%rsi), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm1
	movsd	24(%rsi), %xmm3
	mulsd	%xmm3, %xmm3
	addsd	%xmm3, %xmm1
	movsd	(%rsi), %xmm3
	mulsd	.LChalf(%rip), %xmm3
	mulsd	%xmm1, %xmm3
	addsd	48(%rsi), %xmm3			/* eb */
	subsd	%xmm3, %xmm2			/* ea-eb */
	/* mass */
	movsd	(%rdi), %xmm4
	subsd	(%rsi), %xmm4
	mulsd	%xmm0, %xmm4
	addsd	(%rdx), %xmm4
	movsd	%xmm4, (%rdx)
	/* x-momentum */
	movsd	(%rdi), %xmm4
	mulsd	8(%rdi), %xmm4
	movsd	(%rsi), %xmm5
	mulsd	8(%rsi), %xmm5
	subsd	%xmm5, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	8(%rdx), %xmm4
	movsd	%xmm4, 8(%rdx)
	/* y-momentum */
	movsd	(%rdi), %xmm4
	mulsd	16(%rdi), %xmm4
	movsd	(%rsi), %xmm5
	mulsd	16(%rsi), %xmm5
	subsd	%xmm5, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	16(%rdx), %xmm4
	movsd	%xmm4, 16(%rdx)
	/* z-momentum */
	movsd	(%rdi), %xmm4
	mulsd	24(%rdi), %xmm4
	movsd	(%rsi), %xmm5
	mulsd	24(%rsi), %xmm5
	subsd	%xmm5, %xmm4
	mulsd	%xmm0, %xmm4
	addsd	24(%rdx), %xmm4
	movsd	%xmm4, 24(%rdx)
	/* energy */
	mulsd	%xmm0, %xmm2
	addsd	32(%rdx), %xmm2
	movsd	%xmm2, 32(%rdx)
	ret

	.size	spark_faceflux, .-spark_faceflux

	.section	.rodata
	.balign	16
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.balign	16
.LCsign:
	.quad	0x8000000000000000
	.quad	0x0000000000000000
	.balign	8
.LCone:		.quad	0x3ff0000000000000	/* 1.0 */
.LChalf:	.quad	0x3fe0000000000000	/* 0.5 */
.LCquarter:	.quad	0x3fd0000000000000	/* 0.25 */
.LCtwo:		.quad	0x4000000000000000	/* 2.0 */
.LCthree:	.quad	0x4008000000000000	/* 3.0 */
.LCfour:	.quad	0x4010000000000000	/* 4.0 */
.LC5:		.quad	0x4014000000000000	/* 5.0 */
.LC6:		.quad	0x4018000000000000	/* 6.0 */
.LC7:		.quad	0x401c000000000000	/* 7.0 */
.LC11:		.quad	0x4026000000000000	/* 11.0 */
.LC12:		.quad	0x4028000000000000	/* 12.0 */
.LC13:		.quad	0x402a000000000000	/* 13.0 */
.LC01:		.quad	0x3fb999999999999a	/* 0.1 */
.LC03:		.quad	0x3fd3333333333333	/* 0.3 */
.LC06:		.quad	0x3fe3333333333333	/* 0.6 */
.LC075:		.quad	0x3fe8000000000000	/* 0.75 */
.LC085:		.quad	0x3feb333333333333	/* 0.85 */
.LC1e36:	.quad	0x38754484932d2e72	/* 1e-36 */
.LC1e99:	.double	1e-99

	.section	.note.GNU-stack,"",@progbits
