	.section .rodata
	.p2align 3
.LC_one:       .double 1.0
.LC_half:      .double 0.5
.LC_quarter:   .double 0.25
.LC_c085:      .double 0.85
.LC_c075:      .double 0.75
.LC_c01:       .double 0.1
.LC_g06:       .double 0.6
.LC_g03:       .double 0.3
.LC_eta:       .double 1.0e-99
.LC_beta_eps:  .double 1.0e-36
.LC_three:     .double 3.0
.LC_four:      .double 4.0
.LC_13_12:     .double 1.083333333333333333333333333333
.LC_third:     .double 0.333333333333333333333333333333
.LC_1_6:       .double 0.166666666666666666666666666667
.LC_5_6:       .double 0.833333333333333333333333333333
.LC_7_6:       .double 1.166666666666666666666666666667
.LC_11_6:      .double 1.833333333333333333333333333333
	.p2align 4
.LC_absmask:
	.quad 0x7fffffffffffffff
	.quad 0x7fffffffffffffff

	.equ L_N,        -48
	.equ L_HYBRID,   -64
	.equ L_TINY,     -80
	.equ L_SDENS,    -88
	.equ L_SPRES,    -96
	.equ L_CVISC,   -104
	.equ L_H,       -112
	.equ L_FFLAT,   -120

	.equ L_QM2,     -128
	.equ L_QM1,     -136
	.equ L_Q0,      -144
	.equ L_QP1,     -152
	.equ L_QP2,     -160
	.equ L_B1,      -168
	.equ L_B2,      -176
	.equ L_B3,      -184
	.equ L_TAU,     -192
	.equ L_T1,      -200
	.equ L_T2,      -208
	.equ L_T3,      -216
	.equ L_SP,      -224
	.equ L_SM,      -232
	.equ L_P1,      -240
	.equ L_P2,      -248
	.equ L_P3,      -256
	.equ L_M1,      -264
	.equ L_M2,      -272
	.equ L_M3,      -280
	.equ L_RECP,    -288
	.equ L_RECM,    -296

	.equ L_LRHO,    -304
	.equ L_LU,      -312
	.equ L_LV,      -320
	.equ L_LW,      -328
	.equ L_LP,      -336
	.equ L_LG,      -344
	.equ L_LEPS,    -352
	.equ L_RRHO,    -360
	.equ L_RU,      -368
	.equ L_RV,      -376
	.equ L_RW,      -384
	.equ L_RP,      -392
	.equ L_RG,      -400
	.equ L_REPS,    -408

	.equ L_CL,      -416
	.equ L_CR,      -424
	.equ L_SL,      -432
	.equ L_SR,      -440
	.equ L_QS,      -448
	.equ L_PS,      -456
	.equ L_NL,      -464
	.equ L_DL,      -472
	.equ L_NR,      -480
	.equ L_DR,      -488
	.equ L_EL,      -496
	.equ L_ER,      -504

	.equ L_UL0,     -512
	.equ L_UL1,     -520
	.equ L_UL2,     -528
	.equ L_UL3,     -536
	.equ L_UL4,     -544
	.equ L_UR0,     -552
	.equ L_UR1,     -560
	.equ L_UR2,     -568
	.equ L_UR3,     -576
	.equ L_UR4,     -584

	.equ L_FL0,     -592
	.equ L_FL1,     -600
	.equ L_FL2,     -608
	.equ L_FL3,     -616
	.equ L_FL4,     -624
	.equ L_FR0,     -632
	.equ L_FR1,     -640
	.equ L_FR2,     -648
	.equ L_FR3,     -656
	.equ L_FR4,     -664

	.equ L_USL0,    -672
	.equ L_USL1,    -680
	.equ L_USL2,    -688
	.equ L_USL3,    -696
	.equ L_USL4,    -704
	.equ L_USR0,    -712
	.equ L_USR1,    -720
	.equ L_USR2,    -728
	.equ L_USR3,    -736
	.equ L_USR4,    -744

	.equ L_FO0,     -752
	.equ L_FO1,     -760
	.equ L_FO2,     -768
	.equ L_FO3,     -776
	.equ L_FO4,     -784
	.equ L_NU,      -792
	.equ L_EA,      -800
	.equ L_EB,      -808
	.equ L_HLLPROD, -816
	.equ L_HLLDEN,  -824

	.text
	.p2align 4
	.globl ni_faceflux
	.type ni_faceflux,@function
ni_faceflux:
	pushq %rbp
	movq %rsp,%rbp
	pushq %rbx
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $800,%rsp

	movq %rdi,L_N(%rbp)
	movq %rsi,%r14
	movq %rdx,%r13
	movq %rcx,L_HYBRID(%rbp)
	movq %r8,%rbx
	movsd %xmm0,L_TINY(%rbp)
	movsd %xmm1,L_SDENS(%rbp)
	movsd %xmm2,L_SPRES(%rbp)
	movsd %xmm3,L_CVISC(%rbp)

	/*
	 * Allocate n+2 reconstruction records.  Record m describes cell m-1.
	 * Bytes 0..55 contain Q+, and bytes 56..111 contain Q-.
	 */
	movq L_N(%rbp),%rax
	addq $2,%rax
	imulq $112,%rax,%rax
	addq $15,%rax
	andq $-16,%rax
	subq %rax,%rsp
	movq %rsp,%r15

	xorl %r10d,%r10d
	movq L_N(%rbp),%r11
	addq $2,%r11

.Lcell_loop:
	/* rsi = original cell C, rdi = its reconstruction record. */
	leaq 2(%r10),%rax
	imulq $56,%rax,%rax
	leaq (%r14,%rax),%rsi
	movq %r10,%rax
	imulq $112,%rax,%rax
	leaq (%r15,%rax),%rdi

	/* Delta p and b. */
	movsd 88(%rsi),%xmm0
	subsd -24(%rsi),%xmm0
	andpd .LC_absmask(%rip),%xmm0

	movsd 144(%rsi),%xmm1
	subsd -80(%rsi),%xmm1
	andpd .LC_absmask(%rip),%xmm1
	maxsd .LC_eta(%rip),%xmm1

	movsd %xmm0,%xmm2
	divsd %xmm1,%xmm2

	/* Z = Delta p / (gamma*p). */
	movsd 40(%rsi),%xmm3
	mulsd 32(%rsi),%xmm3
	divsd %xmm3,%xmm0

	/* a = max(0,min(1,(0.85-b)/0.1)). */
	movsd .LC_c085(%rip),%xmm4
	subsd %xmm2,%xmm4
	divsd .LC_c01(%rip),%xmm4
	minsd .LC_one(%rip),%xmm4
	xorpd %xmm5,%xmm5
	maxsd %xmm5,%xmm4

	/* Compression test: u_{C+1} < u_C. */
	movsd 8(%rsi),%xmm5
	comisd 64(%rsi),%xmm5
	ja .Lcompressed

	movsd .LC_one(%rip),%xmm0
	movsd %xmm0,L_FFLAT(%rbp)
	jmp .Lflatten_done

.Lcompressed:
	movsd .LC_c075(%rip),%xmm5
	subsd %xmm0,%xmm5
	divsd .LC_half(%rip),%xmm5
	minsd .LC_one(%rip),%xmm5
	maxsd %xmm5,%xmm4
	movsd %xmm4,L_FFLAT(%rbp)

.Lflatten_done:
	xorl %r9d,%r9d

.Lvariable_loop:
	/* Load q_{-2},...,q_2 for this primitive variable. */
	movsd -112(%rsi,%r9),%xmm0
	movsd %xmm0,L_QM2(%rbp)
	movsd -56(%rsi,%r9),%xmm0
	movsd %xmm0,L_QM1(%rbp)
	movsd (%rsi,%r9),%xmm0
	movsd %xmm0,L_Q0(%rbp)
	movsd 56(%rsi,%r9),%xmm0
	movsd %xmm0,L_QP1(%rbp)
	movsd 112(%rsi,%r9),%xmm0
	movsd %xmm0,L_QP2(%rbp)

	/* beta1 */
	movsd L_QM2(%rbp),%xmm0
	movsd L_QM1(%rbp),%xmm1
	addsd %xmm1,%xmm1
	subsd %xmm1,%xmm0
	addsd L_Q0(%rbp),%xmm0

	movsd L_QM2(%rbp),%xmm2
	movsd L_QM1(%rbp),%xmm1
	mulsd .LC_four(%rip),%xmm1
	subsd %xmm1,%xmm2
	movsd L_Q0(%rbp),%xmm1
	mulsd .LC_three(%rip),%xmm1
	addsd %xmm1,%xmm2

	mulsd %xmm0,%xmm0
	mulsd .LC_13_12(%rip),%xmm0
	mulsd %xmm2,%xmm2
	mulsd .LC_quarter(%rip),%xmm2
	addsd %xmm2,%xmm0
	movsd %xmm0,L_B1(%rbp)

	/* beta2 */
	movsd L_QM1(%rbp),%xmm0
	movsd L_Q0(%rbp),%xmm1
	addsd %xmm1,%xmm1
	subsd %xmm1,%xmm0
	addsd L_QP1(%rbp),%xmm0

	movsd L_QM1(%rbp),%xmm2
	subsd L_QP1(%rbp),%xmm2

	mulsd %xmm0,%xmm0
	mulsd .LC_13_12(%rip),%xmm0
	mulsd %xmm2,%xmm2
	mulsd .LC_quarter(%rip),%xmm2
	addsd %xmm2,%xmm0
	movsd %xmm0,L_B2(%rbp)

	/* beta3 */
	movsd L_Q0(%rbp),%xmm0
	movsd L_QP1(%rbp),%xmm1
	addsd %xmm1,%xmm1
	subsd %xmm1,%xmm0
	addsd L_QP2(%rbp),%xmm0

	movsd L_Q0(%rbp),%xmm2
	mulsd .LC_three(%rip),%xmm2
	movsd L_QP1(%rbp),%xmm1
	mulsd .LC_four(%rip),%xmm1
	subsd %xmm1,%xmm2
	addsd L_QP2(%rbp),%xmm2

	mulsd %xmm0,%xmm0
	mulsd .LC_13_12(%rip),%xmm0
	mulsd %xmm2,%xmm2
	mulsd .LC_quarter(%rip),%xmm2
	addsd %xmm2,%xmm0
	movsd %xmm0,L_B3(%rbp)

	/* tau5 and the three common WENO factors. */
	movsd L_B1(%rbp),%xmm0
	subsd L_B3(%rbp),%xmm0
	andpd .LC_absmask(%rip),%xmm0
	movsd %xmm0,L_TAU(%rbp)

	movsd L_B1(%rbp),%xmm1
	addsd .LC_beta_eps(%rip),%xmm1
	movsd L_TAU(%rbp),%xmm0
	divsd %xmm1,%xmm0
	addsd .LC_one(%rip),%xmm0
	movsd %xmm0,L_T1(%rbp)

	movsd L_B2(%rbp),%xmm1
	addsd .LC_beta_eps(%rip),%xmm1
	movsd L_TAU(%rbp),%xmm0
	divsd %xmm1,%xmm0
	addsd .LC_one(%rip),%xmm0
	movsd %xmm0,L_T2(%rbp)

	movsd L_B3(%rbp),%xmm1
	addsd .LC_beta_eps(%rip),%xmm1
	movsd L_TAU(%rbp),%xmm0
	divsd %xmm1,%xmm0
	addsd .LC_one(%rip),%xmm0
	movsd %xmm0,L_T3(%rbp)

	/* Alpha sums for the plus and minus stencils. */
	movsd L_T1(%rbp),%xmm0
	mulsd .LC_c01(%rip),%xmm0
	movsd L_T2(%rbp),%xmm1
	mulsd .LC_g06(%rip),%xmm1
	addsd %xmm1,%xmm0
	movsd L_T3(%rbp),%xmm1
	mulsd .LC_g03(%rip),%xmm1
	addsd %xmm1,%xmm0
	movsd %xmm0,L_SP(%rbp)

	movsd L_T1(%rbp),%xmm0
	mulsd .LC_g03(%rip),%xmm0
	movsd L_T2(%rbp),%xmm1
	mulsd .LC_g06(%rip),%xmm1
	addsd %xmm1,%xmm0
	movsd L_T3(%rbp),%xmm1
	mulsd .LC_c01(%rip),%xmm1
	addsd %xmm1,%xmm0
	movsd %xmm0,L_SM(%rbp)

	/* P1 */
	movsd L_QM2(%rbp),%xmm0
	mulsd .LC_third(%rip),%xmm0
	movsd L_QM1(%rbp),%xmm1
	mulsd .LC_7_6(%rip),%xmm1
	subsd %xmm1,%xmm0
	movsd L_Q0(%rbp),%xmm1
	mulsd .LC_11_6(%rip),%xmm1
	addsd %xmm1,%xmm0
	movsd %xmm0,L_P1(%rbp)

	/* P2 */
	movsd L_Q0(%rbp),%xmm0
	mulsd .LC_5_6(%rip),%xmm0
	movsd L_QP1(%rbp),%xmm1
	mulsd .LC_third(%rip),%xmm1
	addsd %xmm1,%xmm0
	movsd L_QM1(%rbp),%xmm1
	mulsd .LC_1_6(%rip),%xmm1
	subsd %xmm1,%xmm0
	movsd %xmm0,L_P2(%rbp)

	/* P3 */
	movsd L_Q0(%rbp),%xmm0
	mulsd .LC_third(%rip),%xmm0
	movsd L_QP1(%rbp),%xmm1
	mulsd .LC_5_6(%rip),%xmm1
	addsd %xmm1,%xmm0
	movsd L_QP2(%rbp),%xmm1
	mulsd .LC_1_6(%rip),%xmm1
	subsd %xmm1,%xmm0
	movsd %xmm0,L_P3(%rbp)

	/* M1 */
	movsd L_QM1(%rbp),%xmm0
	mulsd .LC_5_6(%rip),%xmm0
	movsd L_Q0(%rbp),%xmm1
	mulsd .LC_third(%rip),%xmm1
	addsd %xmm1,%xmm0
	movsd L_QM2(%rbp),%xmm1
	mulsd .LC_1_6(%rip),%xmm1
	subsd %xmm1,%xmm0
	movsd %xmm0,L_M1(%rbp)

	/* M2 */
	movsd L_QM1(%rbp),%xmm0
	mulsd .LC_third(%rip),%xmm0
	movsd L_Q0(%rbp),%xmm1
	mulsd .LC_5_6(%rip),%xmm1
	addsd %xmm1,%xmm0
	movsd L_QP1(%rbp),%xmm1
	mulsd .LC_1_6(%rip),%xmm1
	subsd %xmm1,%xmm0
	movsd %xmm0,L_M2(%rbp)

	/* M3 */
	movsd L_Q0(%rbp),%xmm0
	mulsd .LC_11_6(%rip),%xmm0
	movsd L_QP1(%rbp),%xmm1
	mulsd .LC_7_6(%rip),%xmm1
	subsd %xmm1,%xmm0
	movsd L_QP2(%rbp),%xmm1
	mulsd .LC_third(%rip),%xmm1
	addsd %xmm1,%xmm0
	movsd %xmm0,L_M3(%rbp)

	/* Plus-oriented weighted reconstruction. */
	movsd L_T1(%rbp),%xmm0
	mulsd .LC_c01(%rip),%xmm0
	divsd L_SP(%rbp),%xmm0
	mulsd L_P1(%rbp),%xmm0

	movsd L_T2(%rbp),%xmm1
	mulsd .LC_g06(%rip),%xmm1
	divsd L_SP(%rbp),%xmm1
	mulsd L_P2(%rbp),%xmm1
	addsd %xmm1,%xmm0

	movsd L_T3(%rbp),%xmm1
	mulsd .LC_g03(%rip),%xmm1
	divsd L_SP(%rbp),%xmm1
	mulsd L_P3(%rbp),%xmm1
	addsd %xmm1,%xmm0
	movsd %xmm0,L_RECP(%rbp)

	/* Minus-oriented weighted reconstruction. */
	movsd L_T1(%rbp),%xmm0
	mulsd .LC_g03(%rip),%xmm0
	divsd L_SM(%rbp),%xmm0
	mulsd L_M1(%rbp),%xmm0

	movsd L_T2(%rbp),%xmm1
	mulsd .LC_g06(%rip),%xmm1
	divsd L_SM(%rbp),%xmm1
	mulsd L_M2(%rbp),%xmm1
	addsd %xmm1,%xmm0

	movsd L_T3(%rbp),%xmm1
	mulsd .LC_c01(%rip),%xmm1
	divsd L_SM(%rbp),%xmm1
	mulsd L_M3(%rbp),%xmm1
	addsd %xmm1,%xmm0
	movsd %xmm0,L_RECM(%rbp)

	/* Flattening blend. */
	movsd L_FFLAT(%rbp),%xmm2
	movsd L_RECP(%rbp),%xmm0
	mulsd %xmm2,%xmm0
	movsd .LC_one(%rip),%xmm1
	subsd %xmm2,%xmm1
	mulsd L_Q0(%rbp),%xmm1
	addsd %xmm1,%xmm0
	movsd %xmm0,L_RECP(%rbp)

	movsd L_FFLAT(%rbp),%xmm2
	movsd L_RECM(%rbp),%xmm0
	mulsd %xmm2,%xmm0
	movsd .LC_one(%rip),%xmm1
	subsd %xmm2,%xmm1
	mulsd L_Q0(%rbp),%xmm1
	addsd %xmm1,%xmm0
	movsd %xmm0,L_RECM(%rbp)

	/* Joint extrema limiter. */
	movsd L_RECP(%rbp),%xmm0
	subsd L_Q0(%rbp),%xmm0
	movsd L_Q0(%rbp),%xmm1
	subsd L_RECM(%rbp),%xmm1
	mulsd %xmm1,%xmm0
	xorpd %xmm1,%xmm1
	comisd %xmm1,%xmm0
	jbe .Llimit_variable

	movsd L_RECP(%rbp),%xmm0
	movsd L_RECM(%rbp),%xmm1
	jmp .Lstore_variable

.Llimit_variable:
	movsd L_Q0(%rbp),%xmm0
	movsd L_Q0(%rbp),%xmm1

.Lstore_variable:
	movsd %xmm0,(%rdi,%r9)
	movsd %xmm1,56(%rdi,%r9)

	addq $8,%r9
	cmpq $56,%r9
	jne .Lvariable_loop

	incq %r10
	cmpq %r11,%r10
	jb .Lcell_loop

	/*
	 * Face loop:
	 *   rsi = original cell A
	 *   rdi = record A, r8 = record B
	 *   rcx = &shock[f], r9 = &flux[5*f]
	 *   r10 = f, r11 = n+1
	 */
	leaq 112(%r14),%rsi
	movq %r15,%rdi
	leaq 112(%r15),%r8
	movq %r13,%rcx
	movq %rbx,%r9
	xorl %r10d,%r10d
	movq L_N(%rbp),%r11
	incq %r11

.Lface_loop:
	/* Clamp reconstructed densities and pressures. */
	movsd (%rdi),%xmm0
	maxsd L_SDENS(%rbp),%xmm0
	movsd %xmm0,(%rdi)
	movsd 32(%rdi),%xmm0
	maxsd L_SPRES(%rbp),%xmm0
	movsd %xmm0,32(%rdi)

	movsd 56(%r8),%xmm0
	maxsd L_SDENS(%rbp),%xmm0
	movsd %xmm0,56(%r8)
	movsd 88(%r8),%xmm0
	maxsd L_SPRES(%rbp),%xmm0
	movsd %xmm0,88(%r8)

	/* Left state Q+_A. */
	movsd (%rdi),%xmm0
	movsd %xmm0,L_LRHO(%rbp)
	movsd 8(%rdi),%xmm0
	movsd %xmm0,L_LU(%rbp)
	movsd 16(%rdi),%xmm0
	movsd %xmm0,L_LV(%rbp)
	movsd 24(%rdi),%xmm0
	movsd %xmm0,L_LW(%rbp)
	movsd 32(%rdi),%xmm0
	movsd %xmm0,L_LP(%rbp)
	movsd 40(%rdi),%xmm0
	movsd %xmm0,L_LG(%rbp)
	movsd 48(%rdi),%xmm0
	movsd %xmm0,L_LEPS(%rbp)

	/* Right state Q-_B. */
	movsd 56(%r8),%xmm0
	movsd %xmm0,L_RRHO(%rbp)
	movsd 64(%r8),%xmm0
	movsd %xmm0,L_RU(%rbp)
	movsd 72(%r8),%xmm0
	movsd %xmm0,L_RV(%rbp)
	movsd 80(%r8),%xmm0
	movsd %xmm0,L_RW(%rbp)
	movsd 88(%r8),%xmm0
	movsd %xmm0,L_RP(%rbp)
	movsd 96(%r8),%xmm0
	movsd %xmm0,L_RG(%rbp)
	movsd 104(%r8),%xmm0
	movsd %xmm0,L_REPS(%rbp)

	movq (%rcx),%rax
	orq 8(%rcx),%rax
	movq %rax,L_H(%rbp)

	/* After clamping both states are positive; test them against tau. */
	movsd L_LRHO(%rbp),%xmm0
	comisd L_TINY(%rbp),%xmm0
	jb .Lvacuum
	movsd L_LP(%rbp),%xmm0
	comisd L_TINY(%rbp),%xmm0
	jb .Lvacuum
	movsd L_RRHO(%rbp),%xmm0
	comisd L_TINY(%rbp),%xmm0
	jb .Lvacuum
	movsd L_RP(%rbp),%xmm0
	comisd L_TINY(%rbp),%xmm0
	jb .Lvacuum

	/* Sound speeds. */
	movsd L_LG(%rbp),%xmm0
	mulsd L_LP(%rbp),%xmm0
	divsd L_LRHO(%rbp),%xmm0
	sqrtsd %xmm0,%xmm0
	movsd %xmm0,L_CL(%rbp)

	movsd L_RG(%rbp),%xmm0
	mulsd L_RP(%rbp),%xmm0
	divsd L_RRHO(%rbp),%xmm0
	sqrtsd %xmm0,%xmm0
	movsd %xmm0,L_CR(%rbp)

	/* Signal speeds. */
	movsd L_LU(%rbp),%xmm0
	subsd L_CL(%rbp),%xmm0
	movsd L_RU(%rbp),%xmm1
	subsd L_CR(%rbp),%xmm1
	minsd %xmm1,%xmm0
	movsd %xmm0,L_SL(%rbp)

	movsd L_LU(%rbp),%xmm0
	addsd L_CL(%rbp),%xmm0
	movsd L_RU(%rbp),%xmm1
	addsd L_CR(%rbp),%xmm1
	maxsd %xmm1,%xmm0
	movsd %xmm0,L_SR(%rbp)

	/* Total energies. */
	movsd L_LU(%rbp),%xmm0
	mulsd %xmm0,%xmm0
	movsd L_LV(%rbp),%xmm1
	mulsd %xmm1,%xmm1
	addsd %xmm1,%xmm0
	movsd L_LW(%rbp),%xmm1
	mulsd %xmm1,%xmm1
	addsd %xmm1,%xmm0
	mulsd L_LRHO(%rbp),%xmm0
	mulsd .LC_half(%rip),%xmm0
	addsd L_LEPS(%rbp),%xmm0
	movsd %xmm0,L_EL(%rbp)

	movsd L_RU(%rbp),%xmm0
	mulsd %xmm0,%xmm0
	movsd L_RV(%rbp),%xmm1
	mulsd %xmm1,%xmm1
	addsd %xmm1,%xmm0
	movsd L_RW(%rbp),%xmm1
	mulsd %xmm1,%xmm1
	addsd %xmm1,%xmm0
	mulsd L_RRHO(%rbp),%xmm0
	mulsd .LC_half(%rip),%xmm0
	addsd L_REPS(%rbp),%xmm0
	movsd %xmm0,L_ER(%rbp)

	/* Left conserved state and physical flux. */
	movsd L_LRHO(%rbp),%xmm0
	movsd %xmm0,L_UL0(%rbp)
	mulsd L_LU(%rbp),%xmm0
	movsd %xmm0,L_UL1(%rbp)
	movsd %xmm0,L_FL0(%rbp)
	mulsd L_LU(%rbp),%xmm0
	addsd L_LP(%rbp),%xmm0
	movsd %xmm0,L_FL1(%rbp)

	movsd L_LRHO(%rbp),%xmm0
	mulsd L_LV(%rbp),%xmm0
	movsd %xmm0,L_UL2(%rbp)
	movsd L_UL1(%rbp),%xmm1
	mulsd L_LV(%rbp),%xmm1
	movsd %xmm1,L_FL2(%rbp)

	movsd L_LRHO(%rbp),%xmm0
	mulsd L_LW(%rbp),%xmm0
	movsd %xmm0,L_UL3(%rbp)
	movsd L_UL1(%rbp),%xmm1
	mulsd L_LW(%rbp),%xmm1
	movsd %xmm1,L_FL3(%rbp)

	movsd L_EL(%rbp),%xmm0
	movsd %xmm0,L_UL4(%rbp)
	addsd L_LP(%rbp),%xmm0
	mulsd L_LU(%rbp),%xmm0
	movsd %xmm0,L_FL4(%rbp)

	/* Right conserved state and physical flux. */
	movsd L_RRHO(%rbp),%xmm0
	movsd %xmm0,L_UR0(%rbp)
	mulsd L_RU(%rbp),%xmm0
	movsd %xmm0,L_UR1(%rbp)
	movsd %xmm0,L_FR0(%rbp)
	mulsd L_RU(%rbp),%xmm0
	addsd L_RP(%rbp),%xmm0
	movsd %xmm0,L_FR1(%rbp)

	movsd L_RRHO(%rbp),%xmm0
	mulsd L_RV(%rbp),%xmm0
	movsd %xmm0,L_UR2(%rbp)
	movsd L_UR1(%rbp),%xmm1
	mulsd L_RV(%rbp),%xmm1
	movsd %xmm1,L_FR2(%rbp)

	movsd L_RRHO(%rbp),%xmm0
	mulsd L_RW(%rbp),%xmm0
	movsd %xmm0,L_UR3(%rbp)
	movsd L_UR1(%rbp),%xmm1
	mulsd L_RW(%rbp),%xmm1
	movsd %xmm1,L_FR3(%rbp)

	movsd L_ER(%rbp),%xmm0
	movsd %xmm0,L_UR4(%rbp)
	addsd L_RP(%rbp),%xmm0
	mulsd L_RU(%rbp),%xmm0
	movsd %xmm0,L_FR4(%rbp)

	/* Hybrid shocks use HLL instead of HLLC. */
	cmpq $0,L_HYBRID(%rbp)
	je .Lhllc
	cmpq $0,L_H(%rbp)
	jne .Lhybrid

.Lhllc:
	/* N_L = S_L-u_L, N_R = S_R-u_R. */
	movsd L_SL(%rbp),%xmm0
	subsd L_LU(%rbp),%xmm0
	movsd %xmm0,L_NL(%rbp)
	movsd L_SR(%rbp),%xmm0
	subsd L_RU(%rbp),%xmm0
	movsd %xmm0,L_NR(%rbp)

	/* Contact speed q*. */
	movsd L_RRHO(%rbp),%xmm0
	mulsd L_NR(%rbp),%xmm0
	movsd %xmm0,%xmm2
	mulsd L_RU(%rbp),%xmm0

	movsd L_LRHO(%rbp),%xmm1
	mulsd L_NL(%rbp),%xmm1
	movsd %xmm1,%xmm3
	mulsd L_LU(%rbp),%xmm1

	subsd %xmm1,%xmm0
	addsd L_LP(%rbp),%xmm0
	subsd L_RP(%rbp),%xmm0
	subsd %xmm3,%xmm2
	divsd %xmm2,%xmm0
	movsd %xmm0,L_QS(%rbp)

	/* D_L, D_R and p*. */
	movsd L_SL(%rbp),%xmm0
	subsd L_QS(%rbp),%xmm0
	movsd %xmm0,L_DL(%rbp)
	movsd L_SR(%rbp),%xmm0
	subsd L_QS(%rbp),%xmm0
	movsd %xmm0,L_DR(%rbp)

	movsd L_LRHO(%rbp),%xmm0
	mulsd L_NL(%rbp),%xmm0
	movsd L_QS(%rbp),%xmm1
	subsd L_LU(%rbp),%xmm1
	mulsd %xmm1,%xmm0
	addsd L_LP(%rbp),%xmm0
	movsd %xmm0,L_PS(%rbp)

	/* HLLC branch selection. */
	xorpd %xmm7,%xmm7
	movsd L_SL(%rbp),%xmm0
	comisd %xmm7,%xmm0
	jae .Luse_FL

	movsd L_QS(%rbp),%xmm0
	comisd %xmm7,%xmm0
	jae .Lstar_left

	movsd L_SR(%rbp),%xmm0
	comisd %xmm7,%xmm0
	jae .Lstar_right
	jmp .Luse_FR

.Lstar_left:
	/* U*_L. */
	movsd L_LRHO(%rbp),%xmm0
	mulsd L_NL(%rbp),%xmm0
	divsd L_DL(%rbp),%xmm0
	movsd %xmm0,L_USL0(%rbp)

	movsd L_USL0(%rbp),%xmm0
	mulsd L_QS(%rbp),%xmm0
	movsd %xmm0,L_USL1(%rbp)

	movsd L_USL0(%rbp),%xmm0
	mulsd L_LV(%rbp),%xmm0
	movsd %xmm0,L_USL2(%rbp)

	movsd L_USL0(%rbp),%xmm0
	mulsd L_LW(%rbp),%xmm0
	movsd %xmm0,L_USL3(%rbp)

	movsd L_EL(%rbp),%xmm0
	mulsd L_NL(%rbp),%xmm0
	movsd L_PS(%rbp),%xmm1
	mulsd L_QS(%rbp),%xmm1
	addsd %xmm1,%xmm0
	movsd L_LP(%rbp),%xmm1
	mulsd L_LU(%rbp),%xmm1
	subsd %xmm1,%xmm0
	divsd L_DL(%rbp),%xmm0
	movsd %xmm0,L_USL4(%rbp)

	/* F_L + S_L (U*_L-U_L). */
	xorl %eax,%eax
.Lstar_left_loop:
	movsd L_USL0(%rbp,%rax),%xmm0
	subsd L_UL0(%rbp,%rax),%xmm0
	mulsd L_SL(%rbp),%xmm0
	addsd L_FL0(%rbp,%rax),%xmm0
	movsd %xmm0,L_FO0(%rbp,%rax)
	addq $8,%rax
	cmpq $40,%rax
	jne .Lstar_left_loop
	jmp .Lviscosity

.Lstar_right:
	/* U*_R. */
	movsd L_RRHO(%rbp),%xmm0
	mulsd L_NR(%rbp),%xmm0
	divsd L_DR(%rbp),%xmm0
	movsd %xmm0,L_USR0(%rbp)

	movsd L_USR0(%rbp),%xmm0
	mulsd L_QS(%rbp),%xmm0
	movsd %xmm0,L_USR1(%rbp)

	movsd L_USR0(%rbp),%xmm0
	mulsd L_RV(%rbp),%xmm0
	movsd %xmm0,L_USR2(%rbp)

	movsd L_USR0(%rbp),%xmm0
	mulsd L_RW(%rbp),%xmm0
	movsd %xmm0,L_USR3(%rbp)

	movsd L_ER(%rbp),%xmm0
	mulsd L_NR(%rbp),%xmm0
	movsd L_PS(%rbp),%xmm1
	mulsd L_QS(%rbp),%xmm1
	addsd %xmm1,%xmm0
	movsd L_RP(%rbp),%xmm1
	mulsd L_RU(%rbp),%xmm1
	subsd %xmm1,%xmm0
	divsd L_DR(%rbp),%xmm0
	movsd %xmm0,L_USR4(%rbp)

	/* F_R + S_R (U*_R-U_R). */
	xorl %eax,%eax
.Lstar_right_loop:
	movsd L_USR0(%rbp,%rax),%xmm0
	subsd L_UR0(%rbp,%rax),%xmm0
	mulsd L_SR(%rbp),%xmm0
	addsd L_FR0(%rbp,%rax),%xmm0
	movsd %xmm0,L_FO0(%rbp,%rax)
	addq $8,%rax
	cmpq $40,%rax
	jne .Lstar_right_loop
	jmp .Lviscosity

.Luse_FL:
	xorl %eax,%eax
.Luse_FL_loop:
	movsd L_FL0(%rbp,%rax),%xmm0
	movsd %xmm0,L_FO0(%rbp,%rax)
	addq $8,%rax
	cmpq $40,%rax
	jne .Luse_FL_loop
	jmp .Lviscosity

.Luse_FR:
	xorl %eax,%eax
.Luse_FR_loop:
	movsd L_FR0(%rbp,%rax),%xmm0
	movsd %xmm0,L_FO0(%rbp,%rax)
	addq $8,%rax
	cmpq $40,%rax
	jne .Luse_FR_loop
	jmp .Lviscosity

.Lhybrid:
	xorpd %xmm7,%xmm7

	/* S_L > 0: F_L. */
	movsd L_SL(%rbp),%xmm0
	comisd %xmm7,%xmm0
	ja .Luse_FL

	/* S_L <= 0 and S_R < 0: F_R. */
	movsd L_SR(%rbp),%xmm0
	comisd %xmm7,%xmm0
	jb .Luse_FR

	/* Otherwise use the HLL flux. */
	movsd L_SR(%rbp),%xmm0
	mulsd L_SL(%rbp),%xmm0
	movsd %xmm0,L_HLLPROD(%rbp)
	movsd L_SR(%rbp),%xmm0
	subsd L_SL(%rbp),%xmm0
	movsd %xmm0,L_HLLDEN(%rbp)

	xorl %eax,%eax
.Lhll_loop:
	movsd L_SR(%rbp),%xmm0
	mulsd L_FL0(%rbp,%rax),%xmm0
	movsd L_SL(%rbp),%xmm1
	mulsd L_FR0(%rbp,%rax),%xmm1
	subsd %xmm1,%xmm0

	movsd L_UR0(%rbp,%rax),%xmm1
	subsd L_UL0(%rbp,%rax),%xmm1
	mulsd L_HLLPROD(%rbp),%xmm1
	addsd %xmm1,%xmm0

	divsd L_HLLDEN(%rbp),%xmm0
	movsd %xmm0,L_FO0(%rbp,%rax)
	addq $8,%rax
	cmpq $40,%rax
	jne .Lhll_loop
	jmp .Lviscosity

.Lvacuum:
	xorpd %xmm0,%xmm0
	movsd %xmm0,L_FO0(%rbp)
	movsd %xmm0,L_FO1(%rbp)
	movsd %xmm0,L_FO2(%rbp)
	movsd %xmm0,L_FO3(%rbp)
	movsd %xmm0,L_FO4(%rbp)

.Lviscosity:
	/* nu = cvisc * max(u_A-u_B,0), using unreconstructed cells. */
	movsd 8(%rsi),%xmm0
	subsd 64(%rsi),%xmm0
	xorpd %xmm1,%xmm1
	maxsd %xmm1,%xmm0
	mulsd L_CVISC(%rbp),%xmm0
	movsd %xmm0,L_NU(%rbp)

	/* Mass component. */
	movsd (%rsi),%xmm1
	subsd 56(%rsi),%xmm1
	mulsd L_NU(%rbp),%xmm1
	movsd L_FO0(%rbp),%xmm0
	addsd %xmm1,%xmm0
	movsd %xmm0,L_FO0(%rbp)

	/* X-momentum component. */
	movsd (%rsi),%xmm1
	mulsd 8(%rsi),%xmm1
	movsd 56(%rsi),%xmm2
	mulsd 64(%rsi),%xmm2
	subsd %xmm2,%xmm1
	mulsd L_NU(%rbp),%xmm1
	movsd L_FO1(%rbp),%xmm0
	addsd %xmm1,%xmm0
	movsd %xmm0,L_FO1(%rbp)

	/* Energy of unreconstructed cell A. */
	movsd 8(%rsi),%xmm0
	mulsd %xmm0,%xmm0
	movsd 16(%rsi),%xmm1
	mulsd %xmm1,%xmm1
	addsd %xmm1,%xmm0
	movsd 24(%rsi),%xmm1
	mulsd %xmm1,%xmm1
	addsd %xmm1,%xmm0
	mulsd (%rsi),%xmm0
	mulsd .LC_half(%rip),%xmm0
	addsd 48(%rsi),%xmm0
	movsd %xmm0,L_EA(%rbp)

	/* Energy of unreconstructed cell B. */
	movsd 64(%rsi),%xmm0
	mulsd %xmm0,%xmm0
	movsd 72(%rsi),%xmm1
	mulsd %xmm1,%xmm1
	addsd %xmm1,%xmm0
	movsd 80(%rsi),%xmm1
	mulsd %xmm1,%xmm1
	addsd %xmm1,%xmm0
	mulsd 56(%rsi),%xmm0
	mulsd .LC_half(%rip),%xmm0
	addsd 104(%rsi),%xmm0
	movsd %xmm0,L_EB(%rbp)

	/* Energy flux component. */
	movsd L_EA(%rbp),%xmm1
	subsd L_EB(%rbp),%xmm1
	mulsd L_NU(%rbp),%xmm1
	movsd L_FO4(%rbp),%xmm0
	addsd %xmm1,%xmm0
	movsd %xmm0,L_FO4(%rbp)

	/* Store the five flux components. */
	movsd L_FO0(%rbp),%xmm0
	movsd %xmm0,(%r9)
	movsd L_FO1(%rbp),%xmm0
	movsd %xmm0,8(%r9)
	movsd L_FO2(%rbp),%xmm0
	movsd %xmm0,16(%r9)
	movsd L_FO3(%rbp),%xmm0
	movsd %xmm0,24(%r9)
	movsd L_FO4(%rbp),%xmm0
	movsd %xmm0,32(%r9)

	addq $56,%rsi
	addq $112,%rdi
	addq $112,%r8
	addq $8,%rcx
	addq $40,%r9
	incq %r10
	cmpq %r11,%r10
	jb .Lface_loop

	leaq -40(%rbp),%rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbx
	popq %rbp
	ret
	.size ni_faceflux,.-ni_faceflux

	.section .note.GNU-stack,"",@progbits
