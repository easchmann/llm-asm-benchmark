/* ni_faceflux: WENO reconstruction + HLL/HLLC Riemann flux, x86-64 SysV */

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function

/* ---- stack frame layout (offsets from %rbp) ----
   -8..-40 hold the pushed callee-saved registers, so all frame
   storage starts at -128 and grows downwards.                     */
	.set	PREVP,  -128		/* 7 doubles: -128 .. -72  */
	.set	QMV,    -192		/* 7 doubles               */
	.set	QPV,    -256		/* 7 doubles               */
	.set	ULV,    -296		/* 5 doubles               */
	.set	URV,    -336
	.set	FLV,    -376
	.set	FRV,    -416
	.set	USV,    -456
	.set	UAV,    -496
	.set	UBV,    -536
	.set	TINYV,  -544
	.set	SMALLD, -552
	.set	SMALLP, -560
	.set	CVISCV, -568
	.set	HYBV,   -576
	.set	FSAVE,  -584
	.set	UPTMP,  -592
	.set	SLV,    -600
	.set	SRV,    -608
	.set	NUV,    -616

ni_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$712, %rsp		/* rsp = rbp - 752 */

	movsd	%xmm0, TINYV(%rbp)
	movsd	%xmm1, SMALLD(%rbp)
	movsd	%xmm2, SMALLP(%rbp)
	movsd	%xmm3, CVISCV(%rbp)
	movq	%rcx, HYBV(%rbp)

	leaq	168(%rsi), %rbx		/* qbase: &Q(0,0) */
	movq	%rdx, %r12		/* shock */
	movq	%r8, %r13		/* flux  */
	movq	%rdi, %r15		/* n     */
	movq	$-1, %r14		/* c     */

/* ===================== main cell loop ===================== */
.Lloop:
	imulq	$56, %r14, %rax
	addq	%rbx, %rax		/* rax = &Q(c,0) */

/* ---------------- flattening(q, c) ---------------- */
	movsd	88(%rax), %xmm0		/* Q(c+1,PRES) */
	subsd	-24(%rax), %xmm0	/* - Q(c-1,PRES)  -> dp */
	movsd	144(%rax), %xmm1	/* Q(c+2,PRES) */
	subsd	-80(%rax), %xmm1	/* - Q(c-2,PRES)  -> dp2 */
	andpd	.LCabs(%rip), %xmm0
	andpd	.LCabs(%rip), %xmm1
	maxsd	.LCe99(%rip), %xmm1	/* dp2 > 1e-99 ? dp2 : 1e-99 */
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2		/* b */
	movsd	40(%rax), %xmm3		/* gamc */
	mulsd	32(%rax), %xmm3		/* * pres */
	divsd	%xmm3, %xmm0		/* z */
	movsd	.LC085(%rip), %xmm4
	subsd	%xmm2, %xmm4
	divsd	.LCp1(%rip), %xmm4	/* a = (0.85-b)/0.10 */
	minsd	.LC1(%rip), %xmm4
	maxsd	.LC0(%rip), %xmm4
	movsd	.LC1(%rip), %xmm5	/* f = 1.0 */
	movsd	64(%rax), %xmm6		/* Q(c+1,VELX) */
	ucomisd	8(%rax), %xmm6		/* < Q(c,VELX) ? */
	jae	.Lflat_done
	movsd	.LC075(%rip), %xmm7
	subsd	%xmm0, %xmm7
	divsd	.LChalf(%rip), %xmm7	/* fz = (0.75-z)/0.50 */
	minsd	.LC1(%rip), %xmm7
	movapd	%xmm4, %xmm5
	maxsd	%xmm7, %xmm5		/* f = a > fz ? a : fz */
.Lflat_done:
	minsd	.LC1(%rip), %xmm5
	movsd	%xmm5, FSAVE(%rbp)

/* ---------------- reconstruct(q, c, f, ...) ---------------- */
	xorl	%ecx, %ecx
.Lrec_loop:
	movsd	-112(%rax,%rcx,8), %xmm8	/* s0 */
	movsd	-56(%rax,%rcx,8), %xmm9		/* s1 */
	movsd	(%rax,%rcx,8), %xmm10		/* s2 */
	movsd	56(%rax,%rcx,8), %xmm11		/* s3 */
	movsd	112(%rax,%rcx,8), %xmm12	/* s4 */

	/* b1 */
	movsd	.LC2(%rip), %xmm0
	mulsd	%xmm9, %xmm0
	movapd	%xmm8, %xmm1
	subsd	%xmm0, %xmm1
	addsd	%xmm10, %xmm1			/* t */
	mulsd	%xmm1, %xmm1
	mulsd	.LC1312(%rip), %xmm1
	movsd	.LC4(%rip), %xmm2
	mulsd	%xmm9, %xmm2
	movapd	%xmm8, %xmm3
	subsd	%xmm2, %xmm3
	movsd	.LC3(%rip), %xmm4
	mulsd	%xmm10, %xmm4
	addsd	%xmm4, %xmm3			/* u */
	mulsd	%xmm3, %xmm3
	mulsd	.LCqtr(%rip), %xmm3
	addsd	%xmm3, %xmm1
	movapd	%xmm1, %xmm13			/* b1 */

	/* b2 */
	movsd	.LC2(%rip), %xmm0
	mulsd	%xmm10, %xmm0
	movapd	%xmm9, %xmm1
	subsd	%xmm0, %xmm1
	addsd	%xmm11, %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.LC1312(%rip), %xmm1
	movapd	%xmm9, %xmm3
	subsd	%xmm11, %xmm3
	mulsd	%xmm3, %xmm3
	mulsd	.LCqtr(%rip), %xmm3
	addsd	%xmm3, %xmm1
	movapd	%xmm1, %xmm14			/* b2 */

	/* b3 */
	movsd	.LC2(%rip), %xmm0
	mulsd	%xmm11, %xmm0
	movapd	%xmm10, %xmm1
	subsd	%xmm0, %xmm1
	addsd	%xmm12, %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.LC1312(%rip), %xmm1
	movsd	.LC3(%rip), %xmm2
	mulsd	%xmm10, %xmm2
	movsd	.LC4(%rip), %xmm3
	mulsd	%xmm11, %xmm3
	subsd	%xmm3, %xmm2
	addsd	%xmm12, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	.LCqtr(%rip), %xmm2
	addsd	%xmm2, %xmm1
	movapd	%xmm1, %xmm15			/* b3 */

	/* tau and weights */
	movapd	%xmm13, %xmm0
	subsd	%xmm15, %xmm0
	andpd	.LCabs(%rip), %xmm0		/* tau */
	movsd	.LCe36(%rip), %xmm1
	addsd	%xmm1, %xmm13
	addsd	%xmm1, %xmm14
	addsd	%xmm1, %xmm15
	movapd	%xmm0, %xmm2
	divsd	%xmm13, %xmm2
	addsd	.LC1(%rip), %xmm2
	movapd	%xmm2, %xmm13
	movapd	%xmm0, %xmm2
	divsd	%xmm14, %xmm2
	addsd	.LC1(%rip), %xmm2
	movapd	%xmm2, %xmm14
	movapd	%xmm0, %xmm2
	divsd	%xmm15, %xmm2
	addsd	.LC1(%rip), %xmm2
	movapd	%xmm2, %xmm15

	/* ---- up ---- */
	movsd	.LCp1(%rip), %xmm0
	mulsd	%xmm13, %xmm0			/* w1 */
	movsd	.LCp6(%rip), %xmm1
	mulsd	%xmm14, %xmm1			/* w2 */
	movsd	.LCp3(%rip), %xmm2
	mulsd	%xmm15, %xmm2			/* w3 */
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3			/* sum */
	divsd	%xmm3, %xmm0
	divsd	%xmm3, %xmm1
	divsd	%xmm3, %xmm2
	/* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
	movsd	.LC2(%rip), %xmm4
	mulsd	%xmm8, %xmm4
	movsd	.LC7(%rip), %xmm5
	mulsd	%xmm9, %xmm5
	subsd	%xmm5, %xmm4
	movsd	.LC11(%rip), %xmm5
	mulsd	%xmm10, %xmm5
	addsd	%xmm5, %xmm4
	divsd	.LC6(%rip), %xmm4
	mulsd	%xmm0, %xmm4
	/* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
	movsd	.LC5(%rip), %xmm5
	mulsd	%xmm10, %xmm5
	subsd	%xmm9, %xmm5
	movsd	.LC2(%rip), %xmm6
	mulsd	%xmm11, %xmm6
	addsd	%xmm6, %xmm5
	divsd	.LC6(%rip), %xmm5
	mulsd	%xmm1, %xmm5
	addsd	%xmm5, %xmm4
	/* cp3 = (2*s2 + 5*s3 - s4)/6 */
	movsd	.LC2(%rip), %xmm5
	mulsd	%xmm10, %xmm5
	movsd	.LC5(%rip), %xmm6
	mulsd	%xmm11, %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm12, %xmm5
	divsd	.LC6(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4			/* up (raw) */
	movsd	FSAVE(%rbp), %xmm7
	mulsd	%xmm7, %xmm4
	movsd	.LC1(%rip), %xmm5
	subsd	%xmm7, %xmm5
	mulsd	%xmm10, %xmm5
	addsd	%xmm5, %xmm4
	movsd	%xmm4, UPTMP(%rbp)		/* up */

	/* ---- um ---- */
	movsd	.LCp3(%rip), %xmm0
	mulsd	%xmm13, %xmm0
	movsd	.LCp6(%rip), %xmm1
	mulsd	%xmm14, %xmm1
	movsd	.LCp1(%rip), %xmm2
	mulsd	%xmm15, %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	divsd	%xmm3, %xmm0
	divsd	%xmm3, %xmm1
	divsd	%xmm3, %xmm2
	/* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
	movsd	.LC5(%rip), %xmm4
	mulsd	%xmm9, %xmm4
	subsd	%xmm8, %xmm4
	movsd	.LC2(%rip), %xmm5
	mulsd	%xmm10, %xmm5
	addsd	%xmm5, %xmm4
	divsd	.LC6(%rip), %xmm4
	mulsd	%xmm0, %xmm4
	/* cm2 = (2*s1 + 5*s2 - s3)/6 */
	movsd	.LC2(%rip), %xmm5
	mulsd	%xmm9, %xmm5
	movsd	.LC5(%rip), %xmm6
	mulsd	%xmm10, %xmm6
	addsd	%xmm6, %xmm5
	subsd	%xmm11, %xmm5
	divsd	.LC6(%rip), %xmm5
	mulsd	%xmm1, %xmm5
	addsd	%xmm5, %xmm4
	/* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
	movsd	.LC11(%rip), %xmm5
	mulsd	%xmm10, %xmm5
	movsd	.LC7(%rip), %xmm6
	mulsd	%xmm11, %xmm6
	subsd	%xmm6, %xmm5
	movsd	.LC2(%rip), %xmm6
	mulsd	%xmm12, %xmm6
	addsd	%xmm6, %xmm5
	divsd	.LC6(%rip), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4			/* um (raw) */
	movsd	FSAVE(%rbp), %xmm7
	mulsd	%xmm7, %xmm4
	movsd	.LC1(%rip), %xmm5
	subsd	%xmm7, %xmm5
	mulsd	%xmm10, %xmm5
	addsd	%xmm5, %xmm4			/* um */

	movsd	UPTMP(%rbp), %xmm6		/* up */
	movapd	%xmm6, %xmm0
	subsd	%xmm10, %xmm0			/* up - s2 */
	movapd	%xmm10, %xmm1
	subsd	%xmm4, %xmm1			/* s2 - um */
	mulsd	%xmm1, %xmm0
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0
	ja	.Lrec_keep
	jp	.Lrec_keep			/* unordered: (x<=0) is false */
	movapd	%xmm10, %xmm4
	movapd	%xmm10, %xmm6
.Lrec_keep:
	movsd	%xmm4, QMV(%rbp,%rcx,8)
	movsd	%xmm6, QPV(%rbp,%rcx,8)
	incq	%rcx
	cmpq	$7, %rcx
	jl	.Lrec_loop

	/* floors */
	movsd	SMALLD(%rbp), %xmm0
	movsd	QMV(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, QMV(%rbp)
	movsd	QPV(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, QPV(%rbp)
	movsd	SMALLP(%rbp), %xmm0
	movsd	QMV+32(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, QMV+32(%rbp)
	movsd	QPV+32(%rbp), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, QPV+32(%rbp)

/* ---------------- if (c >= 0) ---------------- */
	testq	%r14, %r14
	js	.Lskip_flux

	imulq	$40, %r14, %rdi
	addq	%r13, %rdi			/* F = flux + 5*c */

	xorl	%esi, %esi			/* hll flag */
	cmpq	$0, HYBV(%rbp)
	je	.Lhll_done
	movq	(%r12,%r14,8), %rax
	orq	8(%r12,%r14,8), %rax
	jz	.Lhll_done
	movl	$1, %esi
.Lhll_done:

/* ---------------- riemann(prevp, qm, hll, tiny, F) ---------------- */
	movsd	PREVP(%rbp), %xmm0
	minsd	QMV(%rbp), %xmm0
	minsd	PREVP+32(%rbp), %xmm0
	minsd	QMV+32(%rbp), %xmm0
	ucomisd	TINYV(%rbp), %xmm0
	jae	.Lri_ok
	xorpd	%xmm1, %xmm1
	movsd	%xmm1, (%rdi)
	movsd	%xmm1, 8(%rdi)
	movsd	%xmm1, 16(%rdi)
	movsd	%xmm1, 24(%rdi)
	movsd	%xmm1, 32(%rdi)
	jmp	.Lafter_riemann			/* viscosity still applies */
.Lri_ok:
	movsd	PREVP+40(%rbp), %xmm0
	mulsd	PREVP+32(%rbp), %xmm0
	divsd	PREVP(%rbp), %xmm0
	sqrtsd	%xmm0, %xmm0			/* al */
	movsd	QMV+40(%rbp), %xmm1
	mulsd	QMV+32(%rbp), %xmm1
	divsd	QMV(%rbp), %xmm1
	sqrtsd	%xmm1, %xmm1			/* ar */
	movsd	PREVP+8(%rbp), %xmm2
	subsd	%xmm0, %xmm2
	movsd	QMV+8(%rbp), %xmm3
	subsd	%xmm1, %xmm3
	minsd	%xmm3, %xmm2
	movsd	%xmm2, SLV(%rbp)		/* sl */
	movsd	PREVP+8(%rbp), %xmm2
	addsd	%xmm0, %xmm2
	movsd	QMV+8(%rbp), %xmm3
	addsd	%xmm1, %xmm3
	maxsd	%xmm3, %xmm2
	movsd	%xmm2, SRV(%rbp)		/* sr */

	leaq	PREVP(%rbp), %rax
	leaq	ULV(%rbp), %r10
	call	.Lcons
	leaq	QMV(%rbp), %rax
	leaq	URV(%rbp), %r10
	call	.Lcons
	leaq	PREVP(%rbp), %rax
	leaq	ULV(%rbp), %r10
	leaq	FLV(%rbp), %r9
	call	.Lphys
	leaq	QMV(%rbp), %rax
	leaq	URV(%rbp), %r10
	leaq	FRV(%rbp), %r9
	call	.Lphys

	testl	%esi, %esi
	jz	.Lri_hllc

	/* ---- HLL ---- */
	movsd	SLV(%rbp), %xmm0
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0
	ja	.Lri_copyfl
	movsd	SRV(%rbp), %xmm1
	ucomisd	%xmm2, %xmm1
	jb	.Lri_copyfr
	movapd	%xmm1, %xmm2
	mulsd	%xmm0, %xmm2			/* sr*sl */
	movapd	%xmm1, %xmm3
	subsd	%xmm0, %xmm3			/* sr-sl */
	xorl	%ecx, %ecx
.Lri_hll_loop:
	movsd	FLV(%rbp,%rcx,8), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	FRV(%rbp,%rcx,8), %xmm5
	mulsd	%xmm0, %xmm5
	subsd	%xmm5, %xmm4
	movsd	URV(%rbp,%rcx,8), %xmm5
	subsd	ULV(%rbp,%rcx,8), %xmm5
	mulsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4
	divsd	%xmm3, %xmm4
	movsd	%xmm4, (%rdi,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jl	.Lri_hll_loop
	jmp	.Lafter_riemann

	/* ---- HLLC ---- */
.Lri_hllc:
	movsd	SLV(%rbp), %xmm0
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm0
	jae	.Lri_copyfl
	movsd	SRV(%rbp), %xmm1
	ucomisd	%xmm2, %xmm1
	jb	.Lri_copyfr
	movapd	%xmm0, %xmm3
	subsd	PREVP+8(%rbp), %xmm3
	mulsd	PREVP(%rbp), %xmm3		/* lm */
	movapd	%xmm1, %xmm4
	subsd	QMV+8(%rbp), %xmm4
	mulsd	QMV(%rbp), %xmm4		/* rm */
	movapd	%xmm4, %xmm5
	mulsd	QMV+8(%rbp), %xmm5
	movapd	%xmm3, %xmm6
	mulsd	PREVP+8(%rbp), %xmm6
	subsd	%xmm6, %xmm5
	addsd	PREVP+32(%rbp), %xmm5
	subsd	QMV+32(%rbp), %xmm5
	movapd	%xmm4, %xmm7
	subsd	%xmm3, %xmm7
	divsd	%xmm7, %xmm5			/* contact */
	movapd	%xmm5, %xmm6
	subsd	PREVP+8(%rbp), %xmm6
	mulsd	%xmm3, %xmm6
	addsd	PREVP+32(%rbp), %xmm6		/* pstar */
	ucomisd	%xmm2, %xmm5
	jb	.Lri_right

	movapd	%xmm0, %xmm13			/* bound = sl */
	movapd	%xmm5, %xmm14
	movapd	%xmm6, %xmm15
	leaq	PREVP(%rbp), %rax
	leaq	ULV(%rbp), %r10
	call	.Lstar
	movsd	SLV(%rbp), %xmm0
	xorl	%ecx, %ecx
.Lri_l_loop:
	movsd	USV(%rbp,%rcx,8), %xmm1
	subsd	ULV(%rbp,%rcx,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	FLV(%rbp,%rcx,8), %xmm1
	movsd	%xmm1, (%rdi,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jl	.Lri_l_loop
	jmp	.Lafter_riemann

.Lri_right:
	movapd	%xmm1, %xmm13			/* bound = sr */
	movapd	%xmm5, %xmm14
	movapd	%xmm6, %xmm15
	leaq	QMV(%rbp), %rax
	leaq	URV(%rbp), %r10
	call	.Lstar
	movsd	SRV(%rbp), %xmm0
	xorl	%ecx, %ecx
.Lri_r_loop:
	movsd	USV(%rbp,%rcx,8), %xmm1
	subsd	URV(%rbp,%rcx,8), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	FRV(%rbp,%rcx,8), %xmm1
	movsd	%xmm1, (%rdi,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jl	.Lri_r_loop
	jmp	.Lafter_riemann

.Lri_copyfl:
	xorl	%ecx, %ecx
.Lri_cfl:
	movsd	FLV(%rbp,%rcx,8), %xmm0
	movsd	%xmm0, (%rdi,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jl	.Lri_cfl
	jmp	.Lafter_riemann

.Lri_copyfr:
	xorl	%ecx, %ecx
.Lri_cfr:
	movsd	FRV(%rbp,%rcx,8), %xmm0
	movsd	%xmm0, (%rdi,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jl	.Lri_cfr

/* ---------------- artificial viscosity ---------------- */
.Lafter_riemann:
	movsd	CVISCV(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	je	.Lskip_flux
	imulq	$56, %r14, %rsi
	addq	%rbx, %rsi			/* b = &Q(c,0)   */
	leaq	-56(%rsi), %rax			/* a = &Q(c-1,0) */
	movsd	8(%rax), %xmm2
	subsd	8(%rsi), %xmm2			/* d */
	maxsd	%xmm1, %xmm2			/* d > 0 ? d : 0 */
	mulsd	%xmm0, %xmm2			/* nu */
	movsd	%xmm2, NUV(%rbp)
	leaq	UAV(%rbp), %r10
	call	.Lcons				/* cons(a, ua) */
	movq	%rsi, %rax
	leaq	UBV(%rbp), %r10
	call	.Lcons				/* cons(b, ub) */
	movsd	NUV(%rbp), %xmm2
	xorl	%ecx, %ecx
.Lvisc_loop:
	movsd	UAV(%rbp,%rcx,8), %xmm0
	subsd	UBV(%rbp,%rcx,8), %xmm0
	mulsd	%xmm2, %xmm0
	addsd	(%rdi,%rcx,8), %xmm0
	movsd	%xmm0, (%rdi,%rcx,8)
	incq	%rcx
	cmpq	$5, %rcx
	jl	.Lvisc_loop

/* ---------------- prevp = qp ---------------- */
.Lskip_flux:
	xorl	%ecx, %ecx
.Lcopy_loop:
	movsd	QPV(%rbp,%rcx,8), %xmm0
	movsd	%xmm0, PREVP(%rbp,%rcx,8)
	incq	%rcx
	cmpq	$7, %rcx
	jl	.Lcopy_loop

	incq	%r14
	cmpq	%r15, %r14
	jle	.Lloop

	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

/* ===================== local helper blocks ===================== */
/* cons: in rax = q, r10 = u ; clobbers xmm0-xmm4 */
.Lcons:
	movsd	(%rax), %xmm0			/* dens */
	movsd	%xmm0, (%r10)
	movsd	8(%rax), %xmm1
	movsd	16(%rax), %xmm2
	movsd	24(%rax), %xmm3
	movapd	%xmm1, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 8(%r10)
	movapd	%xmm2, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 16(%r10)
	movapd	%xmm3, %xmm4
	mulsd	%xmm0, %xmm4
	movsd	%xmm4, 24(%r10)
	mulsd	%xmm1, %xmm1
	mulsd	%xmm2, %xmm2
	mulsd	%xmm3, %xmm3
	addsd	%xmm2, %xmm1
	addsd	%xmm3, %xmm1
	mulsd	.LChalf(%rip), %xmm0
	mulsd	%xmm1, %xmm0
	addsd	48(%rax), %xmm0
	movsd	%xmm0, 32(%r10)
	ret

/* phys: in rax = q, r10 = u, r9 = f ; clobbers xmm0-xmm1 */
.Lphys:
	movsd	8(%rax), %xmm0			/* un */
	movsd	(%r10), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, (%r9)
	movsd	8(%r10), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	32(%rax), %xmm1
	movsd	%xmm1, 8(%r9)
	movsd	16(%r10), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 16(%r9)
	movsd	24(%r10), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 24(%r9)
	movsd	32(%r10), %xmm1
	addsd	32(%rax), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 32(%r9)
	ret

/* star: in rax = q, r10 = u, xmm13 = bound, xmm14 = contact, xmm15 = pstar
   out: us[] at USV(%rbp) ; clobbers xmm0-xmm5 */
.Lstar:
	movsd	8(%rax), %xmm0			/* un */
	movapd	%xmm13, %xmm1
	subsd	%xmm0, %xmm1			/* numer */
	movapd	%xmm13, %xmm2
	subsd	%xmm14, %xmm2			/* denom */
	movsd	(%rax), %xmm3
	mulsd	%xmm1, %xmm3
	divsd	%xmm2, %xmm3			/* us0 */
	movsd	%xmm3, USV(%rbp)
	movsd	16(%r10), %xmm4
	mulsd	%xmm1, %xmm4
	divsd	%xmm2, %xmm4
	movsd	%xmm4, USV+16(%rbp)
	movsd	24(%r10), %xmm4
	mulsd	%xmm1, %xmm4
	divsd	%xmm2, %xmm4
	movsd	%xmm4, USV+24(%rbp)
	movapd	%xmm3, %xmm4
	mulsd	%xmm14, %xmm4
	movsd	%xmm4, USV+8(%rbp)
	movsd	32(%r10), %xmm4
	mulsd	%xmm1, %xmm4
	movapd	%xmm15, %xmm5
	mulsd	%xmm14, %xmm5
	addsd	%xmm5, %xmm4
	movsd	32(%rax), %xmm5
	mulsd	%xmm0, %xmm5
	subsd	%xmm5, %xmm4
	divsd	%xmm2, %xmm4
	movsd	%xmm4, USV+32(%rbp)
	ret

	.size	ni_faceflux, .-ni_faceflux

/* ===================== constants ===================== */
	.section .rodata
	.align	16
.LCabs:	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LC0:	.quad	0x0000000000000000	/* 0.0      */
.LC1:	.quad	0x3ff0000000000000	/* 1.0      */
.LC2:	.quad	0x4000000000000000	/* 2.0      */
.LC3:	.quad	0x4008000000000000	/* 3.0      */
.LC4:	.quad	0x4010000000000000	/* 4.0      */
.LC5:	.quad	0x4014000000000000	/* 5.0      */
.LC6:	.quad	0x4018000000000000	/* 6.0      */
.LC7:	.quad	0x401c000000000000	/* 7.0      */
.LC11:	.quad	0x4026000000000000	/* 11.0     */
.LChalf:.quad	0x3fe0000000000000	/* 0.5      */
.LCqtr:	.quad	0x3fd0000000000000	/* 0.25     */
.LC1312:.quad	0x3ff1555555555555	/* 13.0/12  */
.LCp1:	.quad	0x3fb999999999999a	/* 0.1      */
.LCp3:	.quad	0x3fd3333333333333	/* 0.3      */
.LCp6:	.quad	0x3fe3333333333333	/* 0.6      */
.LC085:	.quad	0x3feb333333333333	/* 0.85     */
.LC075:	.quad	0x3fe8000000000000	/* 0.75     */
.LCe99:	.double	1e-99
.LCe36:	.double	1e-36

	.section .note.GNU-stack,"",@progbits
