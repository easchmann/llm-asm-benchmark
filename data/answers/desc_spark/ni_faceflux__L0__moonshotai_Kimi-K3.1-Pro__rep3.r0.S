	.equ	PREVP,       0
	.equ	QM,         56
	.equ	QP,        112
	.equ	UL,        168
	.equ	UR,        208
	.equ	FL,        248
	.equ	FR,        288
	.equ	US,        328
	.equ	UA,        368
	.equ	UB,        408
	.equ	TINY,      448
	.equ	SMALLDENS, 456
	.equ	SMALLPRES, 464
	.equ	CVISC,     472
	.equ	HYBRID,    480
	.equ	F_PTR,     488
	.equ	MVAL,      496
	.equ	AL,        504
	.equ	AR,        512
	.equ	SL,        520
	.equ	SR,        528
	.equ	LM,        536
	.equ	RM,        544
	.equ	CONTACT,   552
	.equ	PSTAR,     560
	.equ	NUMER,     568
	.equ	DENOM,     576
	.equ	NU,        584
	.equ	B1,        592
	.equ	B2,        600
	.equ	B3,        608
	.equ	TAU,       616
	.equ	F_FLAT,    640
	.equ	ONE_MINUS_F, 648
	.equ	UPVAL,     656
	.equ	CP1,       664
	.equ	CP2,       672
	.equ	CP3,       680
	.equ	CM1,       688
	.equ	CM2,       696
	.equ	CM3,       704
	.equ	QCUR,      712
	.equ	HLL,       720
	.equ	BOUND,     728
	.equ	SCOEF,     736
	.equ	QSTAR,     744
	.equ	USTAR,     752
	.equ	FBASE,     760
	.equ	LOCAL_SIZE, 896

	/* Convert a primitive state to the five conserved variables. */
	.macro	CONS src, dst
	movsd	 0(\src), %xmm0
	movsd	%xmm0,  0(\dst)
	movsd	 8(\src), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1,  8(\dst)
	movsd	16(\src), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 16(\dst)
	movsd	24(\src), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 24(\dst)

	movsd	 8(\src), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	16(\src), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	24(\src), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	.LC_half(%rip), %xmm3
	mulsd	%xmm0, %xmm3
	mulsd	%xmm1, %xmm3
	addsd	48(\src), %xmm3
	movsd	%xmm3, 32(\dst)
	.endm

	/* Form the physical flux from primitive and conserved variables. */
	.macro	PHYS src, conserved, dst
	movsd	8(\src), %xmm0

	movsd	 0(\conserved), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1,  0(\dst)

	movsd	 8(\conserved), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1,  8(\dst)

	movsd	16(\conserved), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 16(\dst)

	movsd	24(\conserved), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 24(\dst)

	movsd	32(\conserved), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 32(\dst)

	movsd	8(\dst), %xmm1
	addsd	32(\src), %xmm1
	movsd	%xmm1, 8(\dst)

	movsd	32(\conserved), %xmm1
	addsd	32(\src), %xmm1
	mulsd	%xmm0, %xmm1
	movsd	%xmm1, 32(\dst)
	.endm

	.section	.rodata
	.p2align	4
.LC_abs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LC_sign:
	.quad	0x8000000000000000
	.quad	0
	.p2align	3
.LC_zero:       .double 0.0
.LC_one:        .double 1.0
.LC_two:        .double 2.0
.LC_three:      .double 3.0
.LC_four:       .double 4.0
.LC_five:       .double 5.0
.LC_six:        .double 6.0
.LC_seven:      .double 7.0
.LC_eleven:     .double 11.0
.LC_half:       .double 0.5
.LC_quarter:    .double 0.25
.LC_13_12:      .double 1.0833333333333333
.LC_085:        .double 0.85
.LC_010:        .double 0.10
.LC_075:        .double 0.75
.LC_050:        .double 0.50
.LC_w01:        .double 0.1
.LC_w03:        .double 0.3
.LC_w06:        .double 0.6
.LC_eps99:      .double 1e-99
.LC_eps36:      .double 1e-36

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$LOCAL_SIZE, %rsp

	movq	%rdi, %r12		/* n */
	movq	%rsi, %r13		/* q */
	movq	%rdx, %r15		/* shock */
	movq	%r8,  %r14		/* flux */
	movq	%rcx, HYBRID(%rsp)
	movsd	%xmm0, TINY(%rsp)
	movsd	%xmm1, SMALLDENS(%rsp)
	movsd	%xmm2, SMALLPRES(%rsp)
	movsd	%xmm3, CVISC(%rsp)

	movq	$-1, %rbx		/* c = -1 */
	leaq	112(%r13), %rax		/* &Q(-1,0) */
	movq	%rax, QCUR(%rsp)

.Lcell_loop:
	/* ------------------------- flattening ------------------------- */
	movq	QCUR(%rsp), %r11

	movsd	88(%r11), %xmm0		/* Q(i+1,PRES) */
	subsd	-24(%r11), %xmm0	/* Q(i-1,PRES) */
	andpd	.LC_abs(%rip), %xmm0	/* dp */

	movsd	144(%r11), %xmm1	/* Q(i+2,PRES) */
	subsd	-80(%r11), %xmm1	/* Q(i-2,PRES) */
	andpd	.LC_abs(%rip), %xmm1	/* dp2 */

	movsd	.LC_eps99(%rip), %xmm2
	maxsd	%xmm1, %xmm2
	movapd	%xmm0, %xmm3
	divsd	%xmm2, %xmm3		/* b */

	movsd	40(%r11), %xmm2		/* gamma */
	mulsd	32(%r11), %xmm2		/* gamma * pressure */
	movapd	%xmm0, %xmm4
	divsd	%xmm2, %xmm4		/* z */

	movsd	.LC_085(%rip), %xmm1
	subsd	%xmm3, %xmm1
	divsd	.LC_010(%rip), %xmm1	/* a */

	movsd	.LC_one(%rip), %xmm2
	ucomisd	%xmm2, %xmm1
	jb	.La_below_one
	movapd	%xmm2, %xmm1
.La_below_one:
	xorpd	%xmm2, %xmm2
	ucomisd	%xmm2, %xmm1
	ja	.La_ready
	movapd	%xmm2, %xmm1
.La_ready:
	movsd	.LC_one(%rip), %xmm5	/* f = 1 */

	movsd	64(%r11), %xmm2		/* Q(i+1,VELX) */
	ucomisd	8(%r11), %xmm2		/* compare with Q(i,VELX) */
	jae	.Lflat_final_clamp

	movsd	.LC_075(%rip), %xmm3
	subsd	%xmm4, %xmm3
	divsd	.LC_050(%rip), %xmm3	/* fz */

	movsd	.LC_one(%rip), %xmm2
	ucomisd	%xmm2, %xmm3
	jb	.Lfz_below_one
	movapd	%xmm2, %xmm3
.Lfz_below_one:
	movapd	%xmm3, %xmm5
	ucomisd	%xmm3, %xmm1
	jbe	.Lflat_final_clamp
	movapd	%xmm1, %xmm5		/* f = max(a,fz) */

.Lflat_final_clamp:
	movsd	.LC_one(%rip), %xmm2
	ucomisd	%xmm2, %xmm5
	jb	.Lflat_store
	movapd	%xmm2, %xmm5
.Lflat_store:
	movsd	%xmm5, F_FLAT(%rsp)
	movsd	.LC_one(%rip), %xmm0
	subsd	%xmm5, %xmm0
	movsd	%xmm0, ONE_MINUS_F(%rsp)

	/* ------------------------ reconstruction ---------------------- */
	xorl	%r10d, %r10d		/* v = 0 */
.Lreconstruct_loop:
	movq	%r10, %r9
	shlq	$3, %r9
	movq	QCUR(%rsp), %r11

	movsd	-112(%r11,%r9,1), %xmm4	/* s0 */
	movsd	 -56(%r11,%r9,1), %xmm5	/* s1 */
	movsd	   0(%r11,%r9,1), %xmm6	/* s2 */
	movsd	  56(%r11,%r9,1), %xmm7	/* s3 */
	movsd	 112(%r11,%r9,1), %xmm8	/* s4 */

	/* cp1 = (2*s0 - 7*s1 + 11*s2)/6 */
	movapd	%xmm4, %xmm0
	addsd	%xmm0, %xmm0
	movapd	%xmm5, %xmm1
	mulsd	.LC_seven(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movapd	%xmm6, %xmm1
	mulsd	.LC_eleven(%rip), %xmm1
	addsd	%xmm1, %xmm0
	divsd	.LC_six(%rip), %xmm0
	movsd	%xmm0, CP1(%rsp)

	/* cp2 = (-s1 + 5*s2 + 2*s3)/6 */
	movapd	%xmm5, %xmm0
	xorpd	.LC_sign(%rip), %xmm0
	movapd	%xmm6, %xmm1
	mulsd	.LC_five(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movapd	%xmm7, %xmm1
	addsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	divsd	.LC_six(%rip), %xmm0
	movsd	%xmm0, CP2(%rsp)

	/* cp3 = (2*s2 + 5*s3 - s4)/6 */
	movapd	%xmm6, %xmm0
	addsd	%xmm0, %xmm0
	movapd	%xmm7, %xmm1
	mulsd	.LC_five(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	%xmm8, %xmm0
	divsd	.LC_six(%rip), %xmm0
	movsd	%xmm0, CP3(%rsp)

	/* cm1 = (-s0 + 5*s1 + 2*s2)/6 */
	movapd	%xmm4, %xmm0
	xorpd	.LC_sign(%rip), %xmm0
	movapd	%xmm5, %xmm1
	mulsd	.LC_five(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movapd	%xmm6, %xmm1
	addsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	divsd	.LC_six(%rip), %xmm0
	movsd	%xmm0, CM1(%rsp)

	/* cm2 = (2*s1 + 5*s2 - s3)/6 */
	movapd	%xmm5, %xmm0
	addsd	%xmm0, %xmm0
	movapd	%xmm6, %xmm1
	mulsd	.LC_five(%rip), %xmm1
	addsd	%xmm1, %xmm0
	subsd	%xmm7, %xmm0
	divsd	.LC_six(%rip), %xmm0
	movsd	%xmm0, CM2(%rsp)

	/* cm3 = (11*s2 - 7*s3 + 2*s4)/6 */
	movapd	%xmm6, %xmm0
	mulsd	.LC_eleven(%rip), %xmm0
	movapd	%xmm7, %xmm1
	mulsd	.LC_seven(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movapd	%xmm8, %xmm1
	addsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	divsd	.LC_six(%rip), %xmm0
	movsd	%xmm0, CM3(%rsp)

	/* b1 */
	movapd	%xmm4, %xmm0
	movapd	%xmm5, %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	%xmm6, %xmm0		/* t */
	mulsd	%xmm0, %xmm0
	mulsd	.LC_13_12(%rip), %xmm0

	movapd	%xmm4, %xmm2
	movapd	%xmm5, %xmm1
	mulsd	.LC_four(%rip), %xmm1
	subsd	%xmm1, %xmm2
	movapd	%xmm6, %xmm1
	mulsd	.LC_three(%rip), %xmm1
	addsd	%xmm1, %xmm2		/* u */
	mulsd	%xmm2, %xmm2
	mulsd	.LC_quarter(%rip), %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, B1(%rsp)

	/* b2 */
	movapd	%xmm5, %xmm0
	movapd	%xmm6, %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	%xmm7, %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_13_12(%rip), %xmm0

	movapd	%xmm5, %xmm2
	subsd	%xmm7, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	.LC_quarter(%rip), %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, B2(%rsp)

	/* b3 */
	movapd	%xmm6, %xmm0
	movapd	%xmm7, %xmm1
	addsd	%xmm1, %xmm1
	subsd	%xmm1, %xmm0
	addsd	%xmm8, %xmm0
	mulsd	%xmm0, %xmm0
	mulsd	.LC_13_12(%rip), %xmm0

	movapd	%xmm6, %xmm2
	mulsd	.LC_three(%rip), %xmm2
	movapd	%xmm7, %xmm1
	mulsd	.LC_four(%rip), %xmm1
	subsd	%xmm1, %xmm2
	addsd	%xmm8, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	.LC_quarter(%rip), %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, B3(%rsp)

	/* tau = abs(b1-b3), followed by the three nonlinear factors. */
	movsd	B1(%rsp), %xmm0
	subsd	B3(%rsp), %xmm0
	andpd	.LC_abs(%rip), %xmm0
	movsd	%xmm0, TAU(%rsp)

	movsd	B1(%rsp), %xmm1
	addsd	.LC_eps36(%rip), %xmm1
	movsd	TAU(%rsp), %xmm0
	divsd	%xmm1, %xmm0
	addsd	.LC_one(%rip), %xmm0
	movsd	%xmm0, B1(%rsp)

	movsd	B2(%rsp), %xmm1
	addsd	.LC_eps36(%rip), %xmm1
	movsd	TAU(%rsp), %xmm0
	divsd	%xmm1, %xmm0
	addsd	.LC_one(%rip), %xmm0
	movsd	%xmm0, B2(%rsp)

	movsd	B3(%rsp), %xmm1
	addsd	.LC_eps36(%rip), %xmm1
	movsd	TAU(%rsp), %xmm0
	divsd	%xmm1, %xmm0
	addsd	.LC_one(%rip), %xmm0
	movsd	%xmm0, B3(%rsp)

	/* up: weights 0.1, 0.6, 0.3 */
	movsd	B1(%rsp), %xmm0
	mulsd	.LC_w01(%rip), %xmm0
	movsd	B2(%rsp), %xmm1
	mulsd	.LC_w06(%rip), %xmm1
	movsd	B3(%rsp), %xmm2
	mulsd	.LC_w03(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3

	divsd	%xmm3, %xmm0
	mulsd	CP1(%rsp), %xmm0
	divsd	%xmm3, %xmm1
	mulsd	CP2(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm3, %xmm2
	mulsd	CP3(%rsp), %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm0, UPVAL(%rsp)

	/* um: weights 0.3, 0.6, 0.1 */
	movsd	B1(%rsp), %xmm0
	mulsd	.LC_w03(%rip), %xmm0
	movsd	B2(%rsp), %xmm1
	mulsd	.LC_w06(%rip), %xmm1
	movsd	B3(%rsp), %xmm2
	mulsd	.LC_w01(%rip), %xmm2
	movapd	%xmm0, %xmm3
	addsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3

	divsd	%xmm3, %xmm0
	mulsd	CM1(%rsp), %xmm0
	divsd	%xmm3, %xmm1
	mulsd	CM2(%rsp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm3, %xmm2
	mulsd	CM3(%rsp), %xmm2
	addsd	%xmm2, %xmm0		/* raw um */

	movsd	F_FLAT(%rsp), %xmm9
	movsd	ONE_MINUS_F(%rsp), %xmm10

	mulsd	%xmm9, %xmm0
	movapd	%xmm6, %xmm1
	mulsd	%xmm10, %xmm1
	addsd	%xmm1, %xmm0		/* flattened um */

	movsd	UPVAL(%rsp), %xmm1
	mulsd	%xmm9, %xmm1
	movapd	%xmm6, %xmm2
	mulsd	%xmm10, %xmm2
	addsd	%xmm2, %xmm1		/* flattened up */

	/* Monotone-preserving fallback. */
	movapd	%xmm1, %xmm2
	subsd	%xmm6, %xmm2		/* up-s2 */
	movapd	%xmm6, %xmm3
	subsd	%xmm0, %xmm3		/* s2-um */
	mulsd	%xmm3, %xmm2
	xorpd	%xmm3, %xmm3
	ucomisd	%xmm3, %xmm2
	jp	.Lreconstruct_keep
	ja	.Lreconstruct_keep
	movapd	%xmm6, %xmm0
	movapd	%xmm6, %xmm1
.Lreconstruct_keep:
	movsd	%xmm0, QM(%rsp,%r9,1)
	movsd	%xmm1, QP(%rsp,%r9,1)

	incq	%r10
	cmpq	$7, %r10
	jne	.Lreconstruct_loop

	/* Density and pressure floors. */
	movsd	QM(%rsp), %xmm0
	ucomisd	SMALLDENS(%rsp), %xmm0
	jp	.Lfloor_qm_d_done
	jae	.Lfloor_qm_d_done
	movsd	SMALLDENS(%rsp), %xmm1
	movsd	%xmm1, QM(%rsp)
.Lfloor_qm_d_done:
	movsd	QM+32(%rsp), %xmm0
	ucomisd	SMALLPRES(%rsp), %xmm0
	jp	.Lfloor_qm_p_done
	jae	.Lfloor_qm_p_done
	movsd	SMALLPRES(%rsp), %xmm1
	movsd	%xmm1, QM+32(%rsp)
.Lfloor_qm_p_done:
	movsd	QP(%rsp), %xmm0
	ucomisd	SMALLDENS(%rsp), %xmm0
	jp	.Lfloor_qp_d_done
	jae	.Lfloor_qp_d_done
	movsd	SMALLDENS(%rsp), %xmm1
	movsd	%xmm1, QP(%rsp)
.Lfloor_qp_d_done:
	movsd	QP+32(%rsp), %xmm0
	ucomisd	SMALLPRES(%rsp), %xmm0
	jp	.Lfloor_qp_p_done
	jae	.Lfloor_qp_p_done
	movsd	SMALLPRES(%rsp), %xmm1
	movsd	%xmm1, QP+32(%rsp)
.Lfloor_qp_p_done:

	testq	%rbx, %rbx
	js	.Lafter_face

	/* F = flux + 5*c */
	movq	%rbx, %rax
	imulq	$40, %rax, %rax
	leaq	(%r14,%rax,1), %rax
	movq	%rax, F_PTR(%rsp)

	/* hll = hybrid && (shock[c] || shock[c+1]) */
	movq	$0, HLL(%rsp)
	cmpq	$0, HYBRID(%rsp)
	je	.Lhll_selected
	movq	(%r15,%rbx,8), %rax
	testq	%rax, %rax
	jne	.Lset_hll
	movq	8(%r15,%rbx,8), %rax
	testq	%rax, %rax
	je	.Lhll_selected
.Lset_hll:
	movq	$1, HLL(%rsp)
.Lhll_selected:

	/* ------------------------- Riemann solver --------------------- */
	leaq	PREVP(%rsp), %rsi	/* L */
	leaq	QM(%rsp), %rdi		/* R */
	movq	F_PTR(%rsp), %r8	/* F */

	/* m = min(L density, R density, L pressure, R pressure) */
	movsd	0(%rsi), %xmm0
	movsd	0(%rdi), %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lmin_density_done
	movapd	%xmm1, %xmm0
.Lmin_density_done:
	movsd	32(%rsi), %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lmin_lp_done
	movapd	%xmm1, %xmm0
.Lmin_lp_done:
	movsd	32(%rdi), %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lmin_rp_done
	movapd	%xmm1, %xmm0
.Lmin_rp_done:
	movsd	%xmm0, MVAL(%rsp)
	ucomisd	TINY(%rsp), %xmm0
	jb	.Lriemann_zero

	/* Sound speeds. */
	movsd	40(%rsi), %xmm0
	mulsd	32(%rsi), %xmm0
	divsd	0(%rsi), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, AL(%rsp)

	movsd	40(%rdi), %xmm0
	mulsd	32(%rdi), %xmm0
	divsd	0(%rdi), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, AR(%rsp)

	/* sl */
	movsd	8(%rsi), %xmm0
	subsd	AL(%rsp), %xmm0
	movsd	8(%rdi), %xmm1
	subsd	AR(%rsp), %xmm1
	ucomisd	%xmm1, %xmm0
	jb	.Lsl_done
	movapd	%xmm1, %xmm0
.Lsl_done:
	movsd	%xmm0, SL(%rsp)

	/* sr */
	movsd	8(%rsi), %xmm0
	addsd	AL(%rsp), %xmm0
	movsd	8(%rdi), %xmm1
	addsd	AR(%rsp), %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lsr_done
	movapd	%xmm1, %xmm0
.Lsr_done:
	movsd	%xmm0, SR(%rsp)

	/* Conserved variables and physical fluxes on both sides. */
	leaq	UL(%rsp), %rax
	CONS	%rsi, %rax
	leaq	UR(%rsp), %rax
	CONS	%rdi, %rax

	leaq	UL(%rsp), %rax
	leaq	FL(%rsp), %rdx
	PHYS	%rsi, %rax, %rdx
	leaq	UR(%rsp), %rax
	leaq	FR(%rsp), %rdx
	PHYS	%rdi, %rax, %rdx

	cmpq	$0, HLL(%rsp)
	je	.Lhllc_entry

	/* HLL branch selection. */
	movsd	SL(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lcopy_fl
	movsd	SR(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_fr

	/* Full HLL flux. */
	movsd	SL(%rsp), %xmm4
	movsd	SR(%rsp), %xmm5
	movapd	%xmm4, %xmm6
	mulsd	%xmm5, %xmm6		/* sl*sr */
	movapd	%xmm5, %xmm7
	subsd	%xmm4, %xmm7		/* sr-sl */
	xorl	%r9d, %r9d
.Lhll_loop:
	movsd	FL(%rsp,%r9,1), %xmm0
	mulsd	%xmm5, %xmm0
	movsd	FR(%rsp,%r9,1), %xmm1
	mulsd	%xmm4, %xmm1
	subsd	%xmm1, %xmm0
	movsd	UR(%rsp,%r9,1), %xmm1
	subsd	UL(%rsp,%r9,1), %xmm1
	mulsd	%xmm6, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm7, %xmm0
	movsd	%xmm0, (%r8,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jne	.Lhll_loop
	jmp	.Lriemann_done

.Lhllc_entry:
	movsd	SL(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lcopy_fl
	movsd	SR(%rsp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Lcopy_fr

	/* HLLC contact speed and star pressure. */
	movsd	SL(%rsp), %xmm0
	subsd	8(%rsi), %xmm0
	mulsd	0(%rsi), %xmm0
	movsd	%xmm0, LM(%rsp)

	movsd	SR(%rsp), %xmm0
	subsd	8(%rdi), %xmm0
	mulsd	0(%rdi), %xmm0
	movsd	%xmm0, RM(%rsp)

	movsd	RM(%rsp), %xmm0
	mulsd	8(%rdi), %xmm0
	movsd	LM(%rsp), %xmm1
	mulsd	8(%rsi), %xmm1
	subsd	%xmm1, %xmm0
	addsd	32(%rsi), %xmm0
	subsd	32(%rdi), %xmm0
	movsd	RM(%rsp), %xmm1
	subsd	LM(%rsp), %xmm1
	divsd	%xmm1, %xmm0
	movsd	%xmm0, CONTACT(%rsp)

	movsd	LM(%rsp), %xmm0
	movapd	CONTACT(%rsp), %xmm1
	subsd	8(%rsi), %xmm1
	mulsd	%xmm1, %xmm0
	addsd	32(%rsi), %xmm0
	movsd	%xmm0, PSTAR(%rsp)

	movsd	CONTACT(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.Lstar_left

	/* Right star state. */
	movq	%rdi, QSTAR(%rsp)
	leaq	UR(%rsp), %rax
	movq	%rax, USTAR(%rsp)
	leaq	FR(%rsp), %rax
	movq	%rax, FBASE(%rsp)
	movsd	SR(%rsp), %xmm0
	movsd	%xmm0, BOUND(%rsp)
	movsd	%xmm0, SCOEF(%rsp)
	jmp	.Lstar_common

.Lstar_left:
	movq	%rsi, QSTAR(%rsp)
	leaq	UL(%rsp), %rax
	movq	%rax, USTAR(%rsp)
	leaq	FL(%rsp), %rax
	movq	%rax, FBASE(%rsp)
	movsd	SL(%rsp), %xmm0
	movsd	%xmm0, BOUND(%rsp)
	movsd	%xmm0, SCOEF(%rsp)

.Lstar_common:
	movq	QSTAR(%rsp), %r10
	movq	USTAR(%rsp), %r11

	movsd	8(%r10), %xmm0		/* un */
	movsd	BOUND(%rsp), %xmm1
	movapd	%xmm1, %xmm2
	subsd	%xmm0, %xmm1		/* numer = bound-un */
	subsd	CONTACT(%rsp), %xmm2	/* denom = bound-contact */
	movsd	%xmm1, NUMER(%rsp)
	movsd	%xmm2, DENOM(%rsp)

	movsd	0(%r10), %xmm3
	mulsd	%xmm1, %xmm3
	divsd	%xmm2, %xmm3
	movsd	%xmm3, US(%rsp)

	movsd	16(%r11), %xmm3
	mulsd	%xmm1, %xmm3
	divsd	%xmm2, %xmm3
	movsd	%xmm3, US+16(%rsp)

	movsd	24(%r11), %xmm3
	mulsd	%xmm1, %xmm3
	divsd	%xmm2, %xmm3
	movsd	%xmm3, US+24(%rsp)

	movsd	US(%rsp), %xmm3
	mulsd	CONTACT(%rsp), %xmm3
	movsd	%xmm3, US+8(%rsp)

	movsd	32(%r11), %xmm3
	mulsd	%xmm1, %xmm3
	movsd	PSTAR(%rsp), %xmm4
	mulsd	CONTACT(%rsp), %xmm4
	addsd	%xmm4, %xmm3
	movsd	32(%r10), %xmm4
	mulsd	%xmm0, %xmm4
	subsd	%xmm4, %xmm3
	divsd	%xmm2, %xmm3
	movsd	%xmm3, US+32(%rsp)

	/* F = physical flux + wave speed * (star state - conserved state). */
	movq	FBASE(%rsp), %rdx
	movsd	SCOEF(%rsp), %xmm4
	xorl	%r9d, %r9d
.Lstar_flux_loop:
	movsd	US(%rsp,%r9,1), %xmm0
	subsd	(%r11,%r9,1), %xmm0
	mulsd	%xmm4, %xmm0
	addsd	(%rdx,%r9,1), %xmm0
	movsd	%xmm0, (%r8,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jne	.Lstar_flux_loop
	jmp	.Lriemann_done

.Lcopy_fl:
	leaq	FL(%rsp), %rsi
	jmp	.Lcopy_five
.Lcopy_fr:
	leaq	FR(%rsp), %rsi
.Lcopy_five:
	xorl	%r9d, %r9d
.Lcopy_five_loop:
	movsd	(%rsi,%r9,1), %xmm0
	movsd	%xmm0, (%r8,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jne	.Lcopy_five_loop
	jmp	.Lriemann_done

.Lriemann_zero:
	pxor	%xmm0, %xmm0
	movsd	%xmm0,  0(%r8)
	movsd	%xmm0,  8(%r8)
	movsd	%xmm0, 16(%r8)
	movsd	%xmm0, 24(%r8)
	movsd	%xmm0, 32(%r8)

.Lriemann_done:
	/* ------------------------- artificial viscosity ---------------- */
	movsd	CVISC(%rsp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	je	.Lafter_face

	movq	QCUR(%rsp), %r11	/* b = &Q(c,0) */
	leaq	-56(%r11), %r10		/* a = &Q(c-1,0) */

	movsd	8(%r10), %xmm0
	subsd	8(%r11), %xmm0		/* d */
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Lvisc_d_positive
	movapd	%xmm1, %xmm0
.Lvisc_d_positive:
	mulsd	CVISC(%rsp), %xmm0
	movsd	%xmm0, NU(%rsp)

	leaq	UA(%rsp), %rax
	CONS	%r10, %rax
	leaq	UB(%rsp), %rax
	CONS	%r11, %rax

	movq	F_PTR(%rsp), %r8
	leaq	UA(%rsp), %rsi
	leaq	UB(%rsp), %rdi
	movsd	NU(%rsp), %xmm4
	xorl	%r9d, %r9d
.Lvisc_loop:
	movsd	(%rsi,%r9,1), %xmm0
	subsd	(%rdi,%r9,1), %xmm0
	mulsd	%xmm4, %xmm0
	movsd	(%r8,%r9,1), %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, (%r8,%r9,1)
	addq	$8, %r9
	cmpq	$40, %r9
	jne	.Lvisc_loop

.Lafter_face:
	/* prevp = qp */
	movups	QP(%rsp), %xmm0
	movups	%xmm0, PREVP(%rsp)
	movups	QP+16(%rsp), %xmm0
	movups	%xmm0, PREVP+16(%rsp)
	movups	QP+32(%rsp), %xmm0
	movups	%xmm0, PREVP+32(%rsp)
	movsd	QP+48(%rsp), %xmm0
	movsd	%xmm0, PREVP+48(%rsp)

	movq	QCUR(%rsp), %rax
	addq	$56, %rax
	movq	%rax, QCUR(%rsp)
	incq	%rbx
	cmpq	%r12, %rbx
	jle	.Lcell_loop

	addq	$LOCAL_SIZE, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret
	.size	ni_faceflux, .-ni_faceflux

	.section	.note.GNU-stack,"",@progbits
