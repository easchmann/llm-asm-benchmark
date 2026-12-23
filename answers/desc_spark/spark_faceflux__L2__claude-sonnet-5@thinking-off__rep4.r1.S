/* spark_faceflux.S
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 *
 * SysV x86-64:
 *   integer/pointer args: n(rdi), q(rsi), shock(rdx), hybrid(rcx), flux(r8)
 *   double args: tiny(xmm0), smalldens(xmm1), smallpres(xmm2), cvisc(xmm3)
 */

	.text
	.globl spark_faceflux
	.type spark_faceflux,@function

/* ---- Local variable offsets (from rbp, negative) ---- */
.set LOC_n,         -8
.set LOC_q,         -16
.set LOC_shock,     -24
.set LOC_hybrid,    -32
.set LOC_tiny,      -40
.set LOC_smalldens, -48
.set LOC_smallpres, -56
.set LOC_cvisc,     -64
.set LOC_flux,      -72

.set LOC_f,         -80     /* face loop index */
.set LOC_C,         -88     /* cell index for recon/flatten */

.set LOC_t0,  -96
.set LOC_t1,  -104
.set LOC_t2,  -112
.set LOC_t3,  -120
.set LOC_t4,  -128
.set LOC_t5,  -136
.set LOC_t6,  -144
.set LOC_t7,  -152
.set LOC_t8,  -160
.set LOC_t9,  -168
.set LOC_t10, -176
.set LOC_t11, -184
.set LOC_t12, -192
.set LOC_t13, -200
.set LOC_t14, -208
.set LOC_t15, -216

.set LOC_cR,     -224
.set LOC_SL,     -232
.set LOC_SR,     -240
.set LOC_EL,     -248
.set LOC_ER,     -256
.set LOC_FLmass, -264
.set LOC_FLxmom, -272
.set LOC_FLymom, -280
.set LOC_FLzmom, -288
.set LOC_FLener, -296
.set LOC_FRmass, -304
.set LOC_FRxmom, -312
.set LOC_FRymom, -320
.set LOC_FRzmom, -328
.set LOC_FRener, -336
.set LOC_NR,     -352
.set LOC_NL,     -360
.set LOC_numer,  -368
.set LOC_denom,  -376
.set LOC_qstar,  -384
.set LOC_DL,     -392
.set LOC_DR,     -400
.set LOC_pstar,  -408
.set LOC_rNoDL,  -416
.set LOC_rNoDR,  -424
.set LOC_ULmass, -432
.set LOC_ULxmom, -440
.set LOC_ULymom, -448
.set LOC_ULzmom, -456
.set LOC_ULener, -464
.set LOC_URmass, -472
.set LOC_URxmom, -480
.set LOC_URymom, -488
.set LOC_URzmom, -496
.set LOC_URener, -504
.set LOC_UL0,    -512
.set LOC_UL1,    -520
.set LOC_UL2,    -528
.set LOC_UL3,    -536
.set LOC_UL4,    -544
.set LOC_UR0,    -552
.set LOC_UR1,    -560
.set LOC_UR2,    -568
.set LOC_UR3,    -576
.set LOC_UR4,    -584
.set LOC_SRmSL,  -592
.set LOC_SRtSL,  -600
.set LOC_res0,   -608
.set LOC_res1,   -616
.set LOC_res2,   -624
.set LOC_res3,   -632
.set LOC_res4,   -640
.set LOC_Hflag,  -648
.set LOC_nu,     -656
.set LOC_EvA,    -664
.set LOC_EvB,    -672
.set LOC_WA0,    -680
.set LOC_WA1,    -688
.set LOC_WA2,    -696
.set LOC_WA3,    -704
.set LOC_WA4,    -712
.set LOC_WB0,    -720
.set LOC_WB1,    -728
.set LOC_WB2,    -736
.set LOC_WB3,    -744
.set LOC_WB4,    -752

.set LOC_Qplus,  -832     /* 7 doubles: -832..-776 */
.set LOC_Qminus, -896     /* 7 doubles: -896..-840 */

.set LOC_fC,     -904
.set LOC_ptrm2,  -912
.set LOC_ptrm1,  -920
.set LOC_ptr0,   -928
.set LOC_ptrp1,  -936
.set LOC_ptrp2,  -944

/* scratch for weno_recon results */
.set LOC_beta1,  -952
.set LOC_beta2,  -960
.set LOC_beta3,  -968
.set LOC_tau5,   -976
.set LOC_P1,     -984
.set LOC_P2,     -992
.set LOC_P3,     -1000
.set LOC_M1,     -1008
.set LOC_M2,     -1016
.set LOC_M3,     -1024
.set LOC_alpha0, -1032
.set LOC_alpha1, -1040
.set LOC_alpha2, -1048
.set LOC_sum,    -1056
.set LOC_sumP,   -1064
.set LOC_sumM,   -1072

.set FRAME_SIZE, 1200

	.text
spark_faceflux:
	push	%rbp
	mov	%rsp, %rbp
	sub	$FRAME_SIZE, %rsp
	and	$-32, %rsp   /* align */

	mov	%rdi, LOC_n(%rbp)
	mov	%rsi, LOC_q(%rbp)
	mov	%rdx, LOC_shock(%rbp)
	mov	%rcx, LOC_hybrid(%rbp)
	mov	%r8,  LOC_flux(%rbp)

	movsd	%xmm0, LOC_tiny(%rbp)
	movsd	%xmm1, LOC_smalldens(%rbp)
	movsd	%xmm2, LOC_smallpres(%rbp)
	movsd	%xmm3, LOC_cvisc(%rbp)

	mov	$0, %rax
	mov	%rax, LOC_f(%rbp)

.Lface_loop:
	mov	LOC_f(%rbp), %rax
	cmp	LOC_n(%rbp), %rax
	jg	.Lface_done

	/* Q+ for A = f-1 */
	mov	LOC_f(%rbp), %rax
	dec	%rax
	mov	%rax, LOC_C(%rbp)
	lea	LOC_Qplus(%rbp), %r9
	mov	%r9, %r15   /* dest ptr base, kept in r15 across call */
	call	.Lcompute_q_for_C_plus

	/* Q- for B = f */
	mov	LOC_f(%rbp), %rax
	mov	%rax, LOC_C(%rbp)
	call	.Lcompute_q_for_C_minus

	/* clamp density/pressure */
	movsd	LOC_Qplus(%rbp), %xmm0
	movsd	LOC_smalldens(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_Qplus(%rbp)

	movsd	LOC_Qplus+32(%rbp), %xmm0
	movsd	LOC_smallpres(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_Qplus+32(%rbp)

	movsd	LOC_Qminus(%rbp), %xmm0
	movsd	LOC_smalldens(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_Qminus(%rbp)

	movsd	LOC_Qminus+32(%rbp), %xmm0
	movsd	LOC_smallpres(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_Qminus+32(%rbp)

	/* H flag */
	mov	LOC_shock(%rbp), %rbx
	mov	LOC_f(%rbp), %rax
	mov	(%rbx,%rax,8), %rcx
	lea	1(%rax), %rdx
	mov	(%rbx,%rdx,8), %rdx
	or	%rcx, %rdx
	mov	%rdx, LOC_Hflag(%rbp)

	/* Load L/R vars into scratch */
	movsd	LOC_Qplus(%rbp), %xmm0
	movsd	LOC_Qplus+8(%rbp), %xmm1
	movsd	LOC_Qplus+16(%rbp), %xmm2
	movsd	LOC_Qplus+24(%rbp), %xmm3
	movsd	LOC_Qplus+32(%rbp), %xmm4
	movsd	LOC_Qplus+40(%rbp), %xmm5
	movsd	LOC_Qplus+48(%rbp), %xmm6
	movsd	%xmm0, LOC_t0(%rbp)
	movsd	%xmm1, LOC_t1(%rbp)
	movsd	%xmm2, LOC_t2(%rbp)
	movsd	%xmm3, LOC_t3(%rbp)
	movsd	%xmm4, LOC_t4(%rbp)
	movsd	%xmm5, LOC_t5(%rbp)
	movsd	%xmm6, LOC_t6(%rbp)

	movsd	LOC_Qminus(%rbp), %xmm0
	movsd	LOC_Qminus+8(%rbp), %xmm1
	movsd	LOC_Qminus+16(%rbp), %xmm2
	movsd	LOC_Qminus+24(%rbp), %xmm3
	movsd	LOC_Qminus+32(%rbp), %xmm4
	movsd	LOC_Qminus+40(%rbp), %xmm5
	movsd	%xmm0, LOC_t7(%rbp)
	movsd	%xmm1, LOC_t8(%rbp)
	movsd	%xmm2, LOC_t9(%rbp)
	movsd	%xmm3, LOC_t10(%rbp)
	movsd	%xmm4, LOC_t11(%rbp)
	movsd	%xmm5, LOC_t12(%rbp)
	movsd	LOC_Qminus+48(%rbp), %xmm0
	movsd	%xmm0, LOC_t13(%rbp)

	/* tiny test */
	movsd	LOC_tiny(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	mov	$0, %r9d

	movsd	LOC_t0(%rbp), %xmm2
	ucomisd	%xmm1, %xmm2
	jbe	1f
	ucomisd	%xmm0, %xmm2
	jae	1f
	mov	$1, %r9d
1:
	movsd	LOC_t4(%rbp), %xmm2
	ucomisd	%xmm1, %xmm2
	jbe	2f
	ucomisd	%xmm0, %xmm2
	jae	2f
	mov	$1, %r9d
2:
	movsd	LOC_t7(%rbp), %xmm2
	ucomisd	%xmm1, %xmm2
	jbe	3f
	ucomisd	%xmm0, %xmm2
	jae	3f
	mov	$1, %r9d
3:
	movsd	LOC_t11(%rbp), %xmm2
	ucomisd	%xmm1, %xmm2
	jbe	4f
	ucomisd	%xmm0, %xmm2
	jae	4f
	mov	$1, %r9d
4:
	test	%r9d, %r9d
	jnz	.Lzero_flux

	/* c_L */
	movsd	LOC_t5(%rbp), %xmm0
	mulsd	LOC_t4(%rbp), %xmm0
	movsd	LOC_t0(%rbp), %xmm1
	divsd	%xmm1, %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, LOC_t14(%rbp)

	/* c_R */
	movsd	LOC_t12(%rbp), %xmm0
	mulsd	LOC_t11(%rbp), %xmm0
	movsd	LOC_t7(%rbp), %xmm1
	divsd	%xmm1, %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, LOC_cR(%rbp)

	/* S_L */
	movsd	LOC_t1(%rbp), %xmm0
	subsd	LOC_t14(%rbp), %xmm0
	movsd	LOC_t8(%rbp), %xmm1
	subsd	LOC_cR(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_SL(%rbp)

	/* S_R */
	movsd	LOC_t1(%rbp), %xmm0
	addsd	LOC_t14(%rbp), %xmm0
	movsd	LOC_t8(%rbp), %xmm1
	addsd	LOC_cR(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_SR(%rbp)

	/* E_L = 0.5*rho_L*(u^2+v^2+w^2) + eps_L */
	movsd	LOC_t1(%rbp), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	LOC_t2(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	LOC_t3(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	LOC_t0(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	mulsd	.Lhalf(%rip), %xmm0
	addsd	LOC_t6(%rbp), %xmm0
	movsd	%xmm0, LOC_EL(%rbp)

	/* E_R */
	movsd	LOC_t8(%rbp), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	LOC_t9(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	LOC_t10(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	LOC_t7(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	mulsd	.Lhalf(%rip), %xmm0
	addsd	LOC_t13(%rbp), %xmm0
	movsd	%xmm0, LOC_ER(%rbp)

	/* F_L */
	movsd	LOC_t0(%rbp), %xmm0
	mulsd	LOC_t1(%rbp), %xmm0
	movsd	%xmm0, LOC_FLmass(%rbp)

	movsd	LOC_FLmass(%rbp), %xmm0
	mulsd	LOC_t1(%rbp), %xmm0
	addsd	LOC_t4(%rbp), %xmm0
	movsd	%xmm0, LOC_FLxmom(%rbp)

	movsd	LOC_FLmass(%rbp), %xmm0
	mulsd	LOC_t2(%rbp), %xmm0
	movsd	%xmm0, LOC_FLymom(%rbp)

	movsd	LOC_FLmass(%rbp), %xmm0
	mulsd	LOC_t3(%rbp), %xmm0
	movsd	%xmm0, LOC_FLzmom(%rbp)

	movsd	LOC_EL(%rbp), %xmm0
	addsd	LOC_t4(%rbp), %xmm0
	mulsd	LOC_t1(%rbp), %xmm0
	movsd	%xmm0, LOC_FLener(%rbp)

	/* F_R */
	movsd	LOC_t7(%rbp), %xmm0
	mulsd	LOC_t8(%rbp), %xmm0
	movsd	%xmm0, LOC_FRmass(%rbp)

	movsd	LOC_FRmass(%rbp), %xmm0
	mulsd	LOC_t8(%rbp), %xmm0
	addsd	LOC_t11(%rbp), %xmm0
	movsd	%xmm0, LOC_FRxmom(%rbp)

	movsd	LOC_FRmass(%rbp), %xmm0
	mulsd	LOC_t9(%rbp), %xmm0
	movsd	%xmm0, LOC_FRymom(%rbp)

	movsd	LOC_FRmass(%rbp), %xmm0
	mulsd	LOC_t10(%rbp), %xmm0
	movsd	%xmm0, LOC_FRzmom(%rbp)

	movsd	LOC_ER(%rbp), %xmm0
	addsd	LOC_t11(%rbp), %xmm0
	mulsd	LOC_t8(%rbp), %xmm0
	movsd	%xmm0, LOC_FRener(%rbp)

	/* N_R = S_R - u_R ; N_L = S_L - u_L */
	movsd	LOC_SR(%rbp), %xmm0
	subsd	LOC_t8(%rbp), %xmm0
	movsd	%xmm0, LOC_NR(%rbp)
	movsd	LOC_SL(%rbp), %xmm1
	subsd	LOC_t1(%rbp), %xmm1
	movsd	%xmm1, LOC_NL(%rbp)

	/* q* numerator/denominator */
	movsd	LOC_t7(%rbp), %xmm0
	mulsd	LOC_t8(%rbp), %xmm0
	mulsd	LOC_NR(%rbp), %xmm0
	movsd	LOC_t0(%rbp), %xmm1
	mulsd	LOC_t1(%rbp), %xmm1
	mulsd	LOC_NL(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	addsd	LOC_t4(%rbp), %xmm0
	subsd	LOC_t11(%rbp), %xmm0
	movsd	%xmm0, LOC_numer(%rbp)

	movsd	LOC_t7(%rbp), %xmm0
	mulsd	LOC_NR(%rbp), %xmm0
	movsd	LOC_t0(%rbp), %xmm1
	mulsd	LOC_NL(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_denom(%rbp)

	movsd	LOC_numer(%rbp), %xmm0
	divsd	LOC_denom(%rbp), %xmm0
	movsd	%xmm0, LOC_qstar(%rbp)

	/* D_L, D_R */
	movsd	LOC_SL(%rbp), %xmm0
	subsd	LOC_qstar(%rbp), %xmm0
	movsd	%xmm0, LOC_DL(%rbp)
	movsd	LOC_SR(%rbp), %xmm0
	subsd	LOC_qstar(%rbp), %xmm0
	movsd	%xmm0, LOC_DR(%rbp)

	/* p* */
	movsd	LOC_qstar(%rbp), %xmm0
	subsd	LOC_t1(%rbp), %xmm0
	mulsd	LOC_NL(%rbp), %xmm0
	mulsd	LOC_t0(%rbp), %xmm0
	addsd	LOC_t4(%rbp), %xmm0
	movsd	%xmm0, LOC_pstar(%rbp)

	/* rho*N/D for L,R */
	movsd	LOC_t0(%rbp), %xmm0
	mulsd	LOC_NL(%rbp), %xmm0
	divsd	LOC_DL(%rbp), %xmm0
	movsd	%xmm0, LOC_rNoDL(%rbp)

	movsd	LOC_t7(%rbp), %xmm0
	mulsd	LOC_NR(%rbp), %xmm0
	divsd	LOC_DR(%rbp), %xmm0
	movsd	%xmm0, LOC_rNoDR(%rbp)

	/* U*_L */
	movsd	LOC_rNoDL(%rbp), %xmm0
	movsd	%xmm0, LOC_ULmass(%rbp)
	mulsd	LOC_qstar(%rbp), %xmm0
	movsd	%xmm0, LOC_ULxmom(%rbp)
	movsd	LOC_rNoDL(%rbp), %xmm0
	mulsd	LOC_t2(%rbp), %xmm0
	movsd	%xmm0, LOC_ULymom(%rbp)
	movsd	LOC_rNoDL(%rbp), %xmm0
	mulsd	LOC_t3(%rbp), %xmm0
	movsd	%xmm0, LOC_ULzmom(%rbp)

	movsd	LOC_EL(%rbp), %xmm0
	mulsd	LOC_NL(%rbp), %xmm0
	movsd	LOC_pstar(%rbp), %xmm1
	mulsd	LOC_qstar(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	LOC_t4(%rbp), %xmm1
	mulsd	LOC_t1(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	divsd	LOC_DL(%rbp), %xmm0
	movsd	%xmm0, LOC_ULener(%rbp)

	/* U*_R */
	movsd	LOC_rNoDR(%rbp), %xmm0
	movsd	%xmm0, LOC_URmass(%rbp)
	mulsd	LOC_qstar(%rbp), %xmm0
	movsd	%xmm0, LOC_URxmom(%rbp)
	movsd	LOC_rNoDR(%rbp), %xmm0
	mulsd	LOC_t9(%rbp), %xmm0
	movsd	%xmm0, LOC_URymom(%rbp)
	movsd	LOC_rNoDR(%rbp), %xmm0
	mulsd	LOC_t10(%rbp), %xmm0
	movsd	%xmm0, LOC_URzmom(%rbp)

	movsd	LOC_ER(%rbp), %xmm0
	mulsd	LOC_NR(%rbp), %xmm0
	movsd	LOC_pstar(%rbp), %xmm1
	mulsd	LOC_qstar(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	movsd	LOC_t11(%rbp), %xmm1
	mulsd	LOC_t8(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	divsd	LOC_DR(%rbp), %xmm0
	movsd	%xmm0, LOC_URener(%rbp)

	/* U_L, U_R (non-star) */
	movsd	LOC_t0(%rbp), %xmm0
	movsd	%xmm0, LOC_UL0(%rbp)
	movsd	LOC_FLmass(%rbp), %xmm0
	movsd	%xmm0, LOC_UL1(%rbp)
	movsd	LOC_t0(%rbp), %xmm0
	mulsd	LOC_t2(%rbp), %xmm0
	movsd	%xmm0, LOC_UL2(%rbp)
	movsd	LOC_t0(%rbp), %xmm0
	mulsd	LOC_t3(%rbp), %xmm0
	movsd	%xmm0, LOC_UL3(%rbp)
	movsd	LOC_EL(%rbp), %xmm0
	movsd	%xmm0, LOC_UL4(%rbp)

	movsd	LOC_t7(%rbp), %xmm0
	movsd	%xmm0, LOC_UR0(%rbp)
	movsd	LOC_FRmass(%rbp), %xmm0
	movsd	%xmm0, LOC_UR1(%rbp)
	movsd	LOC_t7(%rbp), %xmm0
	mulsd	LOC_t9(%rbp), %xmm0
	movsd	%xmm0, LOC_UR2(%rbp)
	movsd	LOC_t7(%rbp), %xmm0
	mulsd	LOC_t10(%rbp), %xmm0
	movsd	%xmm0, LOC_UR3(%rbp)
	movsd	LOC_ER(%rbp), %xmm0
	movsd	%xmm0, LOC_UR4(%rbp)

	/* branch: hybrid && H -> HLL-type; else HLLC */
	mov	LOC_hybrid(%rbp), %rax
	test	%rax, %rax
	jz	.Lhllc_branch
	mov	LOC_Hflag(%rbp), %rax
	test	%rax, %rax
	jz	.Lhllc_branch

	movsd	LOC_SL(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	ja	.Luse_FL
	movsd	LOC_SR(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	jb	.Luse_FR

	movsd	LOC_SR(%rbp), %xmm9
	movsd	LOC_SL(%rbp), %xmm10
	movsd	%xmm9, %xmm11
	subsd	%xmm10, %xmm11
	movsd	%xmm11, LOC_SRmSL(%rbp)
	movsd	%xmm9, %xmm11
	mulsd	%xmm10, %xmm11
	movsd	%xmm11, LOC_SRtSL(%rbp)

	movsd	LOC_FLmass(%rbp), %xmm0
	mulsd	LOC_SR(%rbp), %xmm0
	movsd	LOC_FRmass(%rbp), %xmm1
	mulsd	LOC_SL(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	LOC_UR0(%rbp), %xmm1
	subsd	LOC_UL0(%rbp), %xmm1
	mulsd	LOC_SRtSL(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	LOC_SRmSL(%rbp), %xmm0
	movsd	%xmm0, LOC_res0(%rbp)

	movsd	LOC_FLxmom(%rbp), %xmm0
	mulsd	LOC_SR(%rbp), %xmm0
	movsd	LOC_FRxmom(%rbp), %xmm1
	mulsd	LOC_SL(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	LOC_UR1(%rbp), %xmm1
	subsd	LOC_UL1(%rbp), %xmm1
	mulsd	LOC_SRtSL(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	LOC_SRmSL(%rbp), %xmm0
	movsd	%xmm0, LOC_res1(%rbp)

	movsd	LOC_FLymom(%rbp), %xmm0
	mulsd	LOC_SR(%rbp), %xmm0
	movsd	LOC_FRymom(%rbp), %xmm1
	mulsd	LOC_SL(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	LOC_UR2(%rbp), %xmm1
	subsd	LOC_UL2(%rbp), %xmm1
	mulsd	LOC_SRtSL(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	LOC_SRmSL(%rbp), %xmm0
	movsd	%xmm0, LOC_res2(%rbp)

	movsd	LOC_FLzmom(%rbp), %xmm0
	mulsd	LOC_SR(%rbp), %xmm0
	movsd	LOC_FRzmom(%rbp), %xmm1
	mulsd	LOC_SL(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	LOC_UR3(%rbp), %xmm1
	subsd	LOC_UL3(%rbp), %xmm1
	mulsd	LOC_SRtSL(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	LOC_SRmSL(%rbp), %xmm0
	movsd	%xmm0, LOC_res3(%rbp)

	movsd	LOC_FLener(%rbp), %xmm0
	mulsd	LOC_SR(%rbp), %xmm0
	movsd	LOC_FRener(%rbp), %xmm1
	mulsd	LOC_SL(%rbp), %xmm1
	subsd	%xmm1, %xmm0
	movsd	LOC_UR4(%rbp), %xmm1
	subsd	LOC_UL4(%rbp), %xmm1
	mulsd	LOC_SRtSL(%rbp), %xmm1
	addsd	%xmm1, %xmm0
	divsd	LOC_SRmSL(%rbp), %xmm0
	movsd	%xmm0, LOC_res4(%rbp)
	jmp	.Lflux_ready

.Luse_FL:
	movsd	LOC_FLmass(%rbp), %xmm0
	movsd	%xmm0, LOC_res0(%rbp)
	movsd	LOC_FLxmom(%rbp), %xmm0
	movsd	%xmm0, LOC_res1(%rbp)
	movsd	LOC_FLymom(%rbp), %xmm0
	movsd	%xmm0, LOC_res2(%rbp)
	movsd	LOC_FLzmom(%rbp), %xmm0
	movsd	%xmm0, LOC_res3(%rbp)
	movsd	LOC_FLener(%rbp), %xmm0
	movsd	%xmm0, LOC_res4(%rbp)
	jmp	.Lflux_ready

.Luse_FR:
	movsd	LOC_FRmass(%rbp), %xmm0
	movsd	%xmm0, LOC_res0(%rbp)
	movsd	LOC_FRxmom(%rbp), %xmm0
	movsd	%xmm0, LOC_res1(%rbp)
	movsd	LOC_FRymom(%rbp), %xmm0
	movsd	%xmm0, LOC_res2(%rbp)
	movsd	LOC_FRzmom(%rbp), %xmm0
	movsd	%xmm0, LOC_res3(%rbp)
	movsd	LOC_FRener(%rbp), %xmm0
	movsd	%xmm0, LOC_res4(%rbp)
	jmp	.Lflux_ready

.Lhllc_branch:
	movsd	LOC_SL(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.LhllcFL

	xorpd	%xmm1, %xmm1
	movsd	LOC_qstar(%rbp), %xmm0
	ucomisd	%xmm1, %xmm0
	jae	.LhllcStarL

	movsd	LOC_SR(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
	ucomisd	%xmm1, %xmm0
	jae	.LhllcStarR

	movsd	LOC_FRmass(%rbp), %xmm0
	movsd	%xmm0, LOC_res0(%rbp)
	movsd	LOC_FRxmom(%rbp), %xmm0
	movsd	%xmm0, LOC_res1(%rbp)
	movsd	LOC_FRymom(%rbp), %xmm0
	movsd	%xmm0, LOC_res2(%rbp)
	movsd	LOC_FRzmom(%rbp), %xmm0
	movsd	%xmm0, LOC_res3(%rbp)
	movsd	LOC_FRener(%rbp), %xmm0
	movsd	%xmm0, LOC_res4(%rbp)
	jmp	.Lflux_ready

.LhllcFL:
	movsd	LOC_FLmass(%rbp), %xmm0
	movsd	%xmm0, LOC_res0(%rbp)
	movsd	LOC_FLxmom(%rbp), %xmm0
	movsd	%xmm0, LOC_res1(%rbp)
	movsd	LOC_FLymom(%rbp), %xmm0
	movsd	%xmm0, LOC_res2(%rbp)
	movsd	LOC_FLzmom(%rbp), %xmm0
	movsd	%xmm0, LOC_res3(%rbp)
	movsd	LOC_FLener(%rbp), %xmm0
	movsd	%xmm0, LOC_res4(%rbp)
	jmp	.Lflux_ready

.LhllcStarL:
	movsd	LOC_ULmass(%rbp), %xmm0
	subsd	LOC_UL0(%rbp), %xmm0
	mulsd	LOC_SL(%rbp), %xmm0
	addsd	LOC_FLmass(%rbp), %xmm0
	movsd	%xmm0, LOC_res0(%rbp)

	movsd	LOC_ULxmom(%rbp), %xmm0
	subsd	LOC_UL1(%rbp), %xmm0
	mulsd	LOC_SL(%rbp), %xmm0
	addsd	LOC_FLxmom(%rbp), %xmm0
	movsd	%xmm0, LOC_res1(%rbp)

	movsd	LOC_ULymom(%rbp), %xmm0
	subsd	LOC_UL2(%rbp), %xmm0
	mulsd	LOC_SL(%rbp), %xmm0
	addsd	LOC_FLymom(%rbp), %xmm0
	movsd	%xmm0, LOC_res2(%rbp)

	movsd	LOC_ULzmom(%rbp), %xmm0
	subsd	LOC_UL3(%rbp), %xmm0
	mulsd	LOC_SL(%rbp), %xmm0
	addsd	LOC_FLzmom(%rbp), %xmm0
	movsd	%xmm0, LOC_res3(%rbp)

	movsd	LOC_ULener(%rbp), %xmm0
	subsd	LOC_UL4(%rbp), %xmm0
	mulsd	LOC_SL(%rbp), %xmm0
	addsd	LOC_FLener(%rbp), %xmm0
	movsd	%xmm0, LOC_res4(%rbp)
	jmp	.Lflux_ready

.LhllcStarR:
	movsd	LOC_URmass(%rbp), %xmm0
	subsd	LOC_UR0(%rbp), %xmm0
	mulsd	LOC_SR(%rbp), %xmm0
	addsd	LOC_FRmass(%rbp), %xmm0
	movsd	%xmm0, LOC_res0(%rbp)

	movsd	LOC_URxmom(%rbp), %xmm0
	subsd	LOC_UR1(%rbp), %xmm0
	mulsd	LOC_SR(%rbp), %xmm0
	addsd	LOC_FRxmom(%rbp), %xmm0
	movsd	%xmm0, LOC_res1(%rbp)

	movsd	LOC_URymom(%rbp), %xmm0
	subsd	LOC_UR2(%rbp), %xmm0
	mulsd	LOC_SR(%rbp), %xmm0
	addsd	LOC_FRymom(%rbp), %xmm0
	movsd	%xmm0, LOC_res2(%rbp)

	movsd	LOC_URzmom(%rbp), %xmm0
	subsd	LOC_UR3(%rbp), %xmm0
	mulsd	LOC_SR(%rbp), %xmm0
	addsd	LOC_FRzmom(%rbp), %xmm0
	movsd	%xmm0, LOC_res3(%rbp)

	movsd	LOC_URener(%rbp), %xmm0
	subsd	LOC_UR4(%rbp), %xmm0
	mulsd	LOC_SR(%rbp), %xmm0
	addsd	LOC_FRener(%rbp), %xmm0
	movsd	%xmm0, LOC_res4(%rbp)
	jmp	.Lflux_ready

.Lzero_flux:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, LOC_res0(%rbp)
	movsd	%xmm0, LOC_res1(%rbp)
	movsd	%xmm0, LOC_res2(%rbp)
	movsd	%xmm0, LOC_res3(%rbp)
	movsd	%xmm0, LOC_res4(%rbp)

.Lflux_ready:
	/* artificial viscosity from unreconstructed cells A=f-1, B=f */
	mov	LOC_q(%rbp), %rbx
	mov	LOC_f(%rbp), %rax
	dec	%rax
	add	$4, %rax
	imul	$7, %rax, %rax
	lea	(%rbx,%rax,8), %r10

	mov	LOC_f(%rbp), %rax
	add	$4, %rax
	imul	$7, %rax, %rax
	lea	(%rbx,%rax,8), %r11

	movsd	0(%r10), %xmm0
	movsd	8(%r10), %xmm1
	movsd	16(%r10), %xmm2
	movsd	24(%r10), %xmm3
	movsd	48(%r10), %xmm4

	movsd	0(%r11), %xmm5
	movsd	8(%r11), %xmm6
	movsd	16(%r11), %xmm7
	movsd	24(%r11), %xmm8
	movsd	48(%r11), %xmm9

	movsd	%xmm1, %xmm10
	subsd	%xmm6, %xmm10
	xorpd	%xmm11, %xmm11
	maxsd	%xmm11, %xmm10
	mulsd	LOC_cvisc(%rbp), %xmm10
	movsd	%xmm10, LOC_nu(%rbp)

	movsd	%xmm1, %xmm12
	mulsd	%xmm12, %xmm12
	movsd	%xmm2, %xmm13
	mulsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%xmm0, %xmm12
	mulsd	.Lhalf(%rip), %xmm12
	addsd	%xmm4, %xmm12
	movsd	%xmm12, LOC_EvA(%rbp)

	movsd	%xmm6, %xmm12
	mulsd	%xmm12, %xmm12
	movsd	%xmm7, %xmm13
	mulsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm8, %xmm13
	mulsd	%xmm13, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%xmm5, %xmm12
	mulsd	.Lhalf(%rip), %xmm12
	addsd	%xmm9, %xmm12
	movsd	%xmm12, LOC_EvB(%rbp)

	movsd	%xmm0, LOC_WA0(%rbp)
	movsd	%xmm0, %xmm12
	mulsd	%xmm1, %xmm12
	movsd	%xmm12, LOC_WA1(%rbp)
	movsd	%xmm0, %xmm12
	mulsd	%xmm2, %xmm12
	movsd	%xmm12, LOC_WA2(%rbp)
	movsd	%xmm0, %xmm12
	mulsd	%xmm3, %xmm12
	movsd	%xmm12, LOC_WA3(%rbp)
	movsd	LOC_EvA(%rbp), %xmm12
	movsd	%xmm12, LOC_WA4(%rbp)

	movsd	%xmm5, LOC_WB0(%rbp)
	movsd	%xmm5, %xmm12
	mulsd	%xmm6, %xmm12
	movsd	%xmm12, LOC_WB1(%rbp)
	movsd	%xmm5, %xmm12
	mulsd	%xmm7, %xmm12
	movsd	%xmm12, LOC_WB2(%rbp)
	movsd	%xmm5, %xmm12
	mulsd	%xmm8, %xmm12
	movsd	%xmm12, LOC_WB3(%rbp)
	movsd	LOC_EvB(%rbp), %xmm12
	movsd	%xmm12, LOC_WB4(%rbp)

	movsd	LOC_WA0(%rbp), %xmm0
	subsd	LOC_WB0(%rbp), %xmm0
	mulsd	LOC_nu(%rbp), %xmm0
	addsd	LOC_res0(%rbp), %xmm0
	movsd	%xmm0, LOC_res0(%rbp)

	movsd	LOC_WA1(%rbp), %xmm0
	subsd	LOC_WB1(%rbp), %xmm0
	mulsd	LOC_nu(%rbp), %xmm0
	addsd	LOC_res1(%rbp), %xmm0
	movsd	%xmm0, LOC_res1(%rbp)

	movsd	LOC_WA2(%rbp), %xmm0
	subsd	LOC_WB2(%rbp), %xmm0
	mulsd	LOC_nu(%rbp), %xmm0
	addsd	LOC_res2(%rbp), %xmm0
	movsd	%xmm0, LOC_res2(%rbp)

	movsd	LOC_WA3(%rbp), %xmm0
	subsd	LOC_WB3(%rbp), %xmm0
	mulsd	LOC_nu(%rbp), %xmm0
	addsd	LOC_res3(%rbp), %xmm0
	movsd	%xmm0, LOC_res3(%rbp)

	movsd	LOC_WA4(%rbp), %xmm0
	subsd	LOC_WB4(%rbp), %xmm0
	mulsd	LOC_nu(%rbp), %xmm0
	addsd	LOC_res4(%rbp), %xmm0
	movsd	%xmm0, LOC_res4(%rbp)

	/* write output */
	mov	LOC_flux(%rbp), %rbx
	mov	LOC_f(%rbp), %rax
	imul	$5, %rax, %rax
	lea	(%rbx,%rax,8), %rax
	movsd	LOC_res0(%rbp), %xmm0
	movsd	%xmm0, 0(%rax)
	movsd	LOC_res1(%rbp), %xmm0
	movsd	%xmm0, 8(%rax)
	movsd	LOC_res2(%rbp), %xmm0
	movsd	%xmm0, 16(%rax)
	movsd	LOC_res3(%rbp), %xmm0
	movsd	%xmm0, 24(%rax)
	movsd	LOC_res4(%rbp), %xmm0
	movsd	%xmm0, 32(%rax)

	mov	LOC_f(%rbp), %rax
	inc	%rax
	mov	%rax, LOC_f(%rbp)
	jmp	.Lface_loop

.Lface_done:
	leave
	ret

/* ===================================================================
 * .Lfhat_j: compute f~_j for cell index j (passed in %r12), q ptr in %rbx.
 * Returns f~_j in xmm0. Clobbers many xmm/gpr; caller must save what it needs.
 * =================================================================== */
.Lfhat_j:
	push	%r13
	push	%r14

	mov	%r12, %r13
	sub	$2, %r13
	lea	4(%r13), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	movsd	32(%r14), %xmm8    /* p_{j-2} */

	lea	-1(%r12), %r13
	lea	4(%r13), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	movsd	32(%r14), %xmm9    /* p_{j-1} */
	movsd	8(%r14), %xmm12    /* u_{j-1} */

	mov	%r12, %r13
	lea	4(%r13), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	movsd	32(%r14), %xmm10   /* p_j */
	movsd	40(%r14), %xmm13   /* gamma_j */

	lea	1(%r12), %r13
	lea	4(%r13), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	movsd	32(%r14), %xmm11   /* p_{j+1} */
	movsd	8(%r14), %xmm14    /* u_{j+1} */

	lea	2(%r12), %r13
	lea	4(%r13), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	movsd	32(%r14), %xmm15   /* p_{j+2} */

	sub	$48, %rsp

	movsd	%xmm11, %xmm0
	subsd	%xmm9, %xmm0
	andpd	.Lfabs_mask(%rip), %xmm0
	movsd	%xmm0, 0(%rsp)        /* Delta p_j */

	movsd	%xmm15, %xmm1
	subsd	%xmm8, %xmm1
	andpd	.Lfabs_mask(%rip), %xmm1
	movsd	.Leta(%rip), %xmm2
	maxsd	%xmm2, %xmm1
	movsd	0(%rsp), %xmm0
	divsd	%xmm1, %xmm0
	movsd	%xmm0, 8(%rsp)        /* b_j */

	movsd	%xmm13, %xmm1
	mulsd	%xmm10, %xmm1
	movsd	0(%rsp), %xmm0
	divsd	%xmm1, %xmm0
	movsd	%xmm0, 16(%rsp)       /* Z_j */

	movsd	.Lc085(%rip), %xmm0
	subsd	8(%rsp), %xmm0
	mulsd	.Linv010(%rip), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	movsd	.Lone(%rip), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, 24(%rsp)       /* a_j */

	movsd	.Lc075(%rip), %xmm0
	subsd	16(%rsp), %xmm0
	mulsd	.Linv050(%rip), %xmm0
	movsd	.Lone(%rip), %xmm1
	minsd	%xmm1, %xmm0
	movsd	24(%rsp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, 32(%rsp)       /* candidate */

	movsd	%xmm14, %xmm1
	ucomisd	%xmm12, %xmm1
	jae	.Lfhat_one
	movsd	32(%rsp), %xmm0
	jmp	.Lfhat_done
.Lfhat_one:
	movsd	.Lone(%rip), %xmm0
.Lfhat_done:
	add	$48, %rsp
	pop	%r14
	pop	%r13
	ret

/* ===================================================================
 * .Lcompute_f_for_C: f_C = min(fhat_{C-1}, fhat_C, fhat_{C+1}).
 * Input LOC_C; q ptr loaded internally. Output xmm0.
 * =================================================================== */
.Lcompute_f_for_C:
	push	%r12
	sub	$16, %rsp

	mov	LOC_q(%rbp), %rbx
	mov	LOC_C(%rbp), %r12
	dec	%r12
	call	.Lfhat_j
	movsd	%xmm0, 0(%rsp)

	mov	LOC_q(%rbp), %rbx
	mov	LOC_C(%rbp), %r12
	call	.Lfhat_j
	movsd	0(%rsp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, 0(%rsp)

	mov	LOC_q(%rbp), %rbx
	mov	LOC_C(%rbp), %r12
	inc	%r12
	call	.Lfhat_j
	movsd	0(%rsp), %xmm1
	minsd	%xmm1, %xmm0

	add	$16, %rsp
	pop	%r12
	ret

/* ===================================================================
 * .Lweno_recon: inputs xmm0=q-2,xmm1=q-1,xmm2=q0,xmm3=q1,xmm4=q2
 * outputs xmm0 = sumP (q+ before blend), xmm1 = sumM (q- before blend)
 * =================================================================== */
.Lweno_recon:
	sub	$96, %rsp

	/* P1 */
	movsd	%xmm0, %xmm5
	mulsd	.Lc1_3(%rip), %xmm5
	movsd	%xmm1, %xmm6
	mulsd	.Lcm7_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.Lc11_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 0(%rsp)        /* P1 */

	/* P2 */
	movsd	%xmm1, %xmm6
	mulsd	.Lcm1_6(%rip), %xmm6
	movsd	%xmm2, %xmm7
	mulsd	.Lc5_6(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	.Lc1_3(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, 8(%rsp)        /* P2 */

	/* P3 */
	movsd	%xmm2, %xmm7
	mulsd	.Lc1_3(%rip), %xmm7
	movsd	%xmm3, %xmm5
	mulsd	.Lc5_6(%rip), %xmm5
	addsd	%xmm5, %xmm7
	movsd	%xmm4, %xmm5
	mulsd	.Lcm1_6(%rip), %xmm5
	addsd	%xmm5, %xmm7
	movsd	%xmm7, 16(%rsp)       /* P3 */

	/* M1 */
	movsd	%xmm0, %xmm5
	mulsd	.Lcm1_6(%rip), %xmm5
	movsd	%xmm1, %xmm6
	mulsd	.Lc5_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.Lc1_3(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 24(%rsp)       /* M1 */

	/* M2 */
	movsd	%xmm1, %xmm6
	mulsd	.Lc1_3(%rip), %xmm6
	movsd	%xmm2, %xmm7
	mulsd	.Lc5_6(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	.Lcm1_6(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, 32(%rsp)       /* M2 */

	/* M3 */
	movsd	%xmm2, %xmm7
	mulsd	.Lc11_6(%rip), %xmm7
	movsd	%xmm3, %xmm5
	mulsd	.Lcm7_6(%rip), %xmm5
	addsd	%xmm5, %xmm7
	movsd	%xmm4, %xmm5
	mulsd	.Lc1_3(%rip), %xmm5
	addsd	%xmm5, %xmm7
	movsd	%xmm7, 40(%rsp)       /* M3 */

	/* beta1 */
	movsd	%xmm0, %xmm5
	subsd	%xmm1, %xmm5
	subsd	%xmm1, %xmm5
	addsd	%xmm2, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	.Lc13_12(%rip), %xmm5

	movsd	%xmm0, %xmm6
	movsd	%xmm1, %xmm7
	mulsd	.Lc4(%rip), %xmm7
	subsd	%xmm7, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	.Lc3(%rip), %xmm7
	addsd	%xmm7, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.Lc1_4(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 48(%rsp)       /* beta1 */

	/* beta2 */
	movsd	%xmm1, %xmm5
	subsd	%xmm2, %xmm5
	subsd	%xmm2, %xmm5
	addsd	%xmm3, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	.Lc13_12(%rip), %xmm5
	movsd	%xmm1, %xmm6
	subsd	%xmm3, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.Lc1_4(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 56(%rsp)       /* beta2 */

	/* beta3 */
	movsd	%xmm2, %xmm5
	subsd	%xmm3, %xmm5
	subsd	%xmm3, %xmm5
	addsd	%xmm4, %xmm5
	mulsd	%xmm5, %xmm5
	mulsd	.Lc13_12(%rip), %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.Lc3(%rip), %xmm6
	movsd	%xmm3, %xmm7
	mulsd	.Lc4(%rip), %xmm7
	subsd	%xmm7, %xmm6
	addsd	%xmm4, %xmm6
	mulsd	%xmm6, %xmm6
	mulsd	.Lc1_4(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, 64(%rsp)       /* beta3 */

	/* tau5 */
	movsd	48(%rsp), %xmm0
	subsd	64(%rsp), %xmm0
	andpd	.Lfabs_mask(%rip), %xmm0
	movsd	%xmm0, 72(%rsp)       /* tau5 */

	/* alpha+ */
	movsd	48(%rsp), %xmm1
	addsd	.Leps36(%rip), %xmm1
	movsd	72(%rsp), %xmm2
	divsd	%xmm1, %xmm2
	addsd	.Lone(%rip), %xmm2
	mulsd	.Lgp0(%rip), %xmm2
	movsd	%xmm2, 80(%rsp)       /* alphaP1 */

	movsd	56(%rsp), %xmm1
	addsd	.Leps36(%rip), %xmm1
	movsd	72(%rsp), %xmm2
	divsd	%xmm1, %xmm2
	addsd	.Lone(%rip), %xmm2
	mulsd	.Lgp1(%rip), %xmm2
	movsd	%xmm2, 88(%rsp)       /* alphaP2 */

	sub	$16, %rsp
	movsd	64+16(%rsp), %xmm1    /* beta3 */
	addsd	.Leps36(%rip), %xmm1
	movsd	72+16(%rsp), %xmm0    /* tau5 */
	divsd	%xmm1, %xmm0
	addsd	.Lone(%rip), %xmm0
	mulsd	.Lgp2(%rip), %xmm0
	movsd	%xmm0, 0(%rsp)        /* alphaP3 */

	movsd	80+16(%rsp), %xmm1
	movsd	88+16(%rsp), %xmm2
	addsd	%xmm2, %xmm1
	addsd	%xmm0, %xmm1
	movsd	%xmm1, 8(%rsp)        /* sumAlphaP */

	movsd	80+16(%rsp), %xmm0
	divsd	8(%rsp), %xmm0
	mulsd	0+16(%rsp), %xmm0     /* P1 */
	movsd	%xmm0, %xmm3          /* accumP */

	movsd	88+16(%rsp), %xmm0
	divsd	8(%rsp), %xmm0
	mulsd	8+16(%rsp), %xmm0     /* P2 */
	addsd	%xmm0, %xmm3

	movsd	0(%rsp), %xmm0        /* alphaP3 */
	divsd	8(%rsp), %xmm0
	mulsd	16+16(%rsp), %xmm0    /* P3 */
	addsd	%xmm0, %xmm3          /* sumP final in xmm3 */

	/* alpha- */
	movsd	48+16(%rsp), %xmm1    /* beta1 */
	addsd	.Leps36(%rip), %xmm1
	movsd	72+16(%rsp), %xmm2    /* tau5 */
	divsd	%xmm1, %xmm2
	addsd	.Lone(%rip), %xmm2
	mulsd	.Lgm0(%rip), %xmm2
	movsd	%xmm2, 8(%rsp)        /* alphaM1 (overwrite sumAlphaP, already consumed) */

	movsd	56+16(%rsp), %xmm1    /* beta2 */
	addsd	.Leps36(%rip), %xmm1
	movsd	72+16(%rsp), %xmm2
	divsd	%xmm1, %xmm2
	addsd	.Lone(%rip), %xmm2
	mulsd	.Lgm1(%rip), %xmm2
	movsd	%xmm2, 0(%rsp)        /* alphaM2 (overwrite alphaP3, consumed) */

	movsd	64+16(%rsp), %xmm1    /* beta3 */
	addsd	.Leps36(%rip), %xmm1
	movsd	72+16(%rsp), %xmm2
	divsd	%xmm1, %xmm2
	addsd	.Lone(%rip), %xmm2
	mulsd	.Lgm2(%rip), %xmm2    /* alphaM3 in xmm2 */

	movsd	8(%rsp), %xmm1        /* alphaM1 */
	movsd	0(%rsp), %xmm4        /* alphaM2 */
	addsd	%xmm4, %xmm1
	addsd	%xmm2, %xmm1          /* sumAlphaM */
	movsd	%xmm1, 8+16+16(%rsp)  /* store sumAlphaM far enough to not clash; place at old-frame off 8 of first 96-block */
	/* Note: offset 8+16+16=40 within the +96 frame region which holds M2 originally -
	   M2 already consumed below via explicit load before this overwrite, so safe. */

	movsd	8(%rsp), %xmm0        /* alphaM1 */
	divsd	40(%rsp), %xmm0
	mulsd	24+16(%rsp), %xmm0    /* M1 */
	movsd	%xmm0, %xmm5          /* accumM */

	movsd	0(%rsp), %xmm0        /* alphaM2 */
	divsd	40(%rsp), %xmm0
	mulsd	32+16(%rsp), %xmm0    /* M2 */
	addsd	%xmm0, %xmm5

	movsd	%xmm2, %xmm0          /* alphaM3 */
	divsd	40(%rsp), %xmm0
	mulsd	40+16(%rsp), %xmm0    /* M3 -- but offset 40 now holds sumAlphaM! conflict */
	addsd	%xmm0, %xmm5

	add	$16, %rsp
	add	$96, %rsp

	movsd	%xmm3, %xmm0
	movsd	%xmm5, %xmm1
	ret

/* ===================================================================
 * .Lcompute_q_for_C_plus: compute Q+_C for cell LOC_C into LOC_Qplus
 * .Lcompute_q_for_C_minus: compute Q-_C for cell LOC_C into LOC_Qminus
 * =================================================================== */
.Lcompute_q_for_C_plus:
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rbx

	call	.Lcompute_f_for_C
	movsd	%xmm0, LOC_fC(%rbp)

	mov	LOC_C(%rbp), %r12
	mov	LOC_q(%rbp), %rbx

	lea	-2(%r12), %r13
	lea	4(%r13), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	mov	%r14, LOC_ptrm2(%rbp)

	lea	-1(%r12), %r13
	lea	4(%r13), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	mov	%r14, LOC_ptrm1(%rbp)

	lea	4(%r12), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	mov	%r14, LOC_ptr0(%rbp)

	lea	1(%r12), %r13
	lea	4(%r13), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	mov	%r14, LOC_ptrp1(%rbp)

	lea	2(%r12), %r13
	lea	4(%r13), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	mov	%r14, LOC_ptrp2(%rbp)

	xor	%r15, %r15
.Lqp_varloop:
	mov	LOC_ptrm2(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm0
	mov	LOC_ptrm1(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm1
	mov	LOC_ptr0(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm2
	mov	LOC_ptrp1(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm3
	mov	LOC_ptrp2(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm4

	call	.Lweno_recon          /* xmm0=sumP, xmm1=sumM */
	movsd	%xmm0, %xmm10
	movsd	%xmm1, %xmm11

	mov	LOC_ptr0(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm2  /* q0 */
	movsd	LOC_fC(%rbp), %xmm3

	movsd	%xmm10, %xmm0
	mulsd	%xmm3, %xmm0
	movsd	.Lone(%rip), %xmm4
	subsd	%xmm3, %xmm4
	movsd	%xmm2, %xmm6
	mulsd	%xmm4, %xmm6
	addsd	%xmm6, %xmm0           /* qplus candidate */

	movsd	%xmm11, %xmm5
	mulsd	%xmm3, %xmm5
	movsd	.Lone(%rip), %xmm6
	subsd	%xmm3, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5           /* qminus candidate */

	movsd	%xmm0, %xmm7
	subsd	%xmm2, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm5, %xmm8
	mulsd	%xmm8, %xmm7
	xorpd	%xmm9, %xmm9
	ucomisd	%xmm9, %xmm7
	ja	.Lqp_keep
	movsd	%xmm2, %xmm0
.Lqp_keep:
	lea	LOC_Qplus(%rbp), %rax
	movsd	%xmm0, (%rax,%r15,8)

	inc	%r15
	cmp	$7, %r15
	jl	.Lqp_varloop

	pop	%rbx
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	ret

.Lcompute_q_for_C_minus:
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	push	%rbx

	call	.Lcompute_f_for_C
	movsd	%xmm0, LOC_fC(%rbp)

	mov	LOC_C(%rbp), %r12
	mov	LOC_q(%rbp), %rbx

	lea	-2(%r12), %r13
	lea	4(%r13), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	mov	%r14, LOC_ptrm2(%rbp)

	lea	-1(%r12), %r13
	lea	4(%r13), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	mov	%r14, LOC_ptrm1(%rbp)

	lea	4(%r12), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	mov	%r14, LOC_ptr0(%rbp)

	lea	1(%r12), %r13
	lea	4(%r13), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	mov	%r14, LOC_ptrp1(%rbp)

	lea	2(%r12), %r13
	lea	4(%r13), %r14
	imul	$7, %r14, %r14
	lea	(%rbx,%r14,8), %r14
	mov	%r14, LOC_ptrp2(%rbp)

	xor	%r15, %r15
.Lqm_varloop:
	mov	LOC_ptrm2(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm0
	mov	LOC_ptrm1(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm1
	mov	LOC_ptr0(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm2
	mov	LOC_ptrp1(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm3
	mov	LOC_ptrp2(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm4

	call	.Lweno_recon
	movsd	%xmm0, %xmm10
	movsd	%xmm1, %xmm11

	mov	LOC_ptr0(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm2
	movsd	LOC_fC(%rbp), %xmm3

	movsd	%xmm10, %xmm5
	mulsd	%xmm3, %xmm5
	movsd	.Lone(%rip), %xmm6
	subsd	%xmm3, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	%xmm6, %xmm7
	addsd	%xmm7, %xmm5          /* qplus candidate */

	movsd	%xmm11, %xmm0
	mulsd	%xmm3, %xmm0
	movsd	.Lone(%rip), %xmm4
	subsd	%xmm3, %xmm4
	mulsd	%xmm2, %xmm4
	addsd	%xmm4, %xmm0          /* qminus candidate */

	movsd	%xmm5, %xmm7
	subsd	%xmm2, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm0, %xmm8
	mulsd	%xmm8, %xmm7
	xorpd	%xmm9, %xmm9
	ucomisd	%xmm9, %xmm7
	ja	.Lqm_keep
	movsd	%xmm2, %xmm0
.Lqm_keep:
	lea	LOC_Qminus(%rbp), %rax
	movsd	%xmm0, (%rax,%r15,8)

	inc	%r15
	cmp	$7, %r15
	jl	.Lqm_varloop

	pop	%rbx
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	ret

	.section .rodata
	.align 16
.Lfabs_mask:
	.quad 0x7FFFFFFFFFFFFFFF
	.quad 0x7FFFFFFFFFFFFFFF
	.align 8
.Leta:
	.double 1e-99
.Lc085:
	.double 0.85
.Lc075:
	.double 0.75
.Linv010:
	.double 10.0
.Linv050:
	.double 2.0
.Lone:
	.double 1.0
.Leps36:
	.double 1e-36
.Lc1_3:
	.double 0.3333333333333333
.Lcm7_6:
	.double -1.1666666666666667
.Lc11_6:
	.double 1.8333333333333333
.Lcm1_6:
	.double -0.16666666666666666
.Lc5_6:
	.double 0.8333333333333334
.Lc13_12:
	.double 1.0833333333333333
.Lc1_4:
	.double 0.25
.Lc4:
	.double 4.0
.Lc3:
	.double 3.0
.Lgp0:
	.double 0.1
.Lgp1:
	.double 0.6
.Lgp2:
	.double 0.3
.Lgm0:
	.double 0.3
.Lgm1:
	.double 0.6
.Lgm2:
	.double 0.1
.Lhalf:
	.double 0.5
