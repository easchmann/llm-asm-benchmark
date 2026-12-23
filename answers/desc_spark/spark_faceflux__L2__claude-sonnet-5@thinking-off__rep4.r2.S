/* spark_faceflux.S
 * void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                      double tiny, double smalldens, double smallpres,
 *                      double cvisc, double *flux)
 */

	.text
	.globl spark_faceflux
	.type spark_faceflux,@function

/* Frame layout (relative to rbp) */
.set LOC_n,         -8
.set LOC_q,         -16
.set LOC_shock,     -24
.set LOC_hybrid,    -32
.set LOC_tiny,      -40
.set LOC_smalldens, -48
.set LOC_smallpres, -56
.set LOC_cvisc,     -64
.set LOC_flux,      -72
.set LOC_f,         -80
.set LOC_C,         -88
.set LOC_fC,        -96

.set LOC_Qplus,   -176   /* 7 doubles, -176..-120 */
.set LOC_Qminus,  -240   /* 7 doubles, -240..-184 */

.set LOC_ptrm2,  -248
.set LOC_ptrm1,  -256
.set LOC_ptr0,   -264
.set LOC_ptrp1,  -272
.set LOC_ptrp2,  -280

.set LOC_Hflag,  -288

/* generic scratch */
.set LOC_t0,  -296
.set LOC_t1,  -304
.set LOC_t2,  -312
.set LOC_t3,  -320
.set LOC_t4,  -328
.set LOC_t5,  -336
.set LOC_t6,  -344
.set LOC_t7,  -352
.set LOC_t8,  -360
.set LOC_t9,  -368
.set LOC_t10, -376
.set LOC_t11, -384
.set LOC_t12, -392
.set LOC_t13, -400
.set LOC_t14, -408
.set LOC_t15, -416

.set LOC_cR,     -424
.set LOC_SL,     -432
.set LOC_SR,     -440
.set LOC_EL,     -448
.set LOC_ER,     -456
.set LOC_FLmass, -464
.set LOC_FLxmom, -472
.set LOC_FLymom, -480
.set LOC_FLzmom, -488
.set LOC_FLener, -496
.set LOC_FRmass, -504
.set LOC_FRxmom, -512
.set LOC_FRymom, -520
.set LOC_FRzmom, -528
.set LOC_FRener, -536
.set LOC_NR,     -544
.set LOC_NL,     -552
.set LOC_numer,  -560
.set LOC_denom,  -568
.set LOC_qstar,  -576
.set LOC_DL,     -584
.set LOC_DR,     -592
.set LOC_pstar,  -600
.set LOC_rNoDL,  -608
.set LOC_rNoDR,  -616
.set LOC_ULmass, -624
.set LOC_ULxmom, -632
.set LOC_ULymom, -640
.set LOC_ULzmom, -648
.set LOC_ULener, -656
.set LOC_URmass, -664
.set LOC_URxmom, -672
.set LOC_URymom, -680
.set LOC_URzmom, -688
.set LOC_URener, -696
.set LOC_UL0,    -704
.set LOC_UL1,    -712
.set LOC_UL2,    -720
.set LOC_UL3,    -728
.set LOC_UL4,    -736
.set LOC_UR0,    -744
.set LOC_UR1,    -752
.set LOC_UR2,    -760
.set LOC_UR3,    -768
.set LOC_UR4,    -776
.set LOC_SRmSL,  -784
.set LOC_SRtSL,  -792
.set LOC_res0,   -800
.set LOC_res1,   -808
.set LOC_res2,   -816
.set LOC_res3,   -824
.set LOC_res4,   -832
.set LOC_nu,     -840
.set LOC_EvA,    -848
.set LOC_EvB,    -856
.set LOC_WA0,    -864
.set LOC_WA1,    -872
.set LOC_WA2,    -880
.set LOC_WA3,    -888
.set LOC_WA4,    -896
.set LOC_WB0,    -904
.set LOC_WB1,    -912
.set LOC_WB2,    -920
.set LOC_WB3,    -928
.set LOC_WB4,    -936

/* weno scratch (per-call, used by .Lweno_recon) */
.set LOC_wP1,   -944
.set LOC_wP2,   -952
.set LOC_wP3,   -960
.set LOC_wM1,   -968
.set LOC_wM2,   -976
.set LOC_wM3,   -984
.set LOC_wB1,   -992
.set LOC_wB2,   -1000
.set LOC_wB3,   -1008
.set LOC_wTau,  -1016
.set LOC_wAP1,  -1024
.set LOC_wAP2,  -1032
.set LOC_wAP3,  -1040
.set LOC_wAM1,  -1048
.set LOC_wAM2,  -1056
.set LOC_wAM3,  -1064
.set LOC_wSumP, -1072
.set LOC_wSumM, -1080
.set LOC_wQ0,   -1088
.set LOC_wQ1,   -1096
.set LOC_wQ2,   -1104
.set LOC_wQ3,   -1112
.set LOC_wQ4,   -1120

/* fhat scratch */
.set LOC_hDp,   -1128
.set LOC_hB,    -1136
.set LOC_hZ,    -1144
.set LOC_hA,    -1152
.set LOC_hCand, -1160

.set FRAME_SIZE, 1280

	.text
spark_faceflux:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$FRAME_SIZE, %rsp
	and	$-32, %rsp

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

	mov	LOC_f(%rbp), %rax
	dec	%rax
	mov	%rax, LOC_C(%rbp)
	call	.Lcompute_q_for_C_plus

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

	/* Load L/R vars into scratch t0..t13 */
	movsd	LOC_Qplus(%rbp), %xmm0
	movsd	%xmm0, LOC_t0(%rbp)
	movsd	LOC_Qplus+8(%rbp), %xmm0
	movsd	%xmm0, LOC_t1(%rbp)
	movsd	LOC_Qplus+16(%rbp), %xmm0
	movsd	%xmm0, LOC_t2(%rbp)
	movsd	LOC_Qplus+24(%rbp), %xmm0
	movsd	%xmm0, LOC_t3(%rbp)
	movsd	LOC_Qplus+32(%rbp), %xmm0
	movsd	%xmm0, LOC_t4(%rbp)
	movsd	LOC_Qplus+40(%rbp), %xmm0
	movsd	%xmm0, LOC_t5(%rbp)
	movsd	LOC_Qplus+48(%rbp), %xmm0
	movsd	%xmm0, LOC_t6(%rbp)

	movsd	LOC_Qminus(%rbp), %xmm0
	movsd	%xmm0, LOC_t7(%rbp)
	movsd	LOC_Qminus+8(%rbp), %xmm0
	movsd	%xmm0, LOC_t8(%rbp)
	movsd	LOC_Qminus+16(%rbp), %xmm0
	movsd	%xmm0, LOC_t9(%rbp)
	movsd	LOC_Qminus+24(%rbp), %xmm0
	movsd	%xmm0, LOC_t10(%rbp)
	movsd	LOC_Qminus+32(%rbp), %xmm0
	movsd	%xmm0, LOC_t11(%rbp)
	movsd	LOC_Qminus+40(%rbp), %xmm0
	movsd	%xmm0, LOC_t12(%rbp)
	movsd	LOC_Qminus+48(%rbp), %xmm0
	movsd	%xmm0, LOC_t13(%rbp)

	/* tiny test: rho_L,p_L,rho_R,p_R each must not be in (0,tiny) */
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

	/* c_L = sqrt(gamma_L*p_L/rho_L) */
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

	/* S_L = min(u_L-c_L, u_R-c_R) */
	movsd	LOC_t1(%rbp), %xmm0
	subsd	LOC_t14(%rbp), %xmm0
	movsd	LOC_t8(%rbp), %xmm1
	subsd	LOC_cR(%rbp), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_SL(%rbp)

	/* S_R = max(u_L+c_L, u_R+c_R) */
	movsd	LOC_t1(%rbp), %xmm0
	addsd	LOC_t14(%rbp), %xmm0
	movsd	LOC_t8(%rbp), %xmm1
	addsd	LOC_cR(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_SR(%rbp)

	/* E_L */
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

	/* N_R, N_L */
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

	/* U_L, U_R non-star */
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

	movsd	LOC_SR(%rbp), %xmm0
	movsd	LOC_SL(%rbp), %xmm1
	movsd	%xmm0, %xmm2
	subsd	%xmm1, %xmm2
	movsd	%xmm2, LOC_SRmSL(%rbp)
	movsd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	movsd	%xmm2, LOC_SRtSL(%rbp)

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

	movsd	LOC_qstar(%rbp), %xmm0
	xorpd	%xmm1, %xmm1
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
	add	$0, %rsp   /* no-op, rsp restored by leave-equivalent below */
	mov	%rbp, %rsp
	sub	$40, %rsp    /* undo nothing; real restore follows */
	/* Properly restore: we saved rbx,r12,r13,r14,r15 right after pushing rbp */
	mov	%rbp, %rax
	/* Recompute rsp to point just above saved regs: rbp - 0 (since rbp itself
	   was pushed first, then 5 regs). We stored them via push after mov rbp,rsp,
	   so to restore we just need rsp = rbp - 40, then pop in reverse order. */
	lea	-40(%rbp), %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

/* ===================================================================
 * .Lfhat_j: compute f~_j for cell index j (in %r12), q ptr in %rbx (caller
 * must set these before calling). Returns f~_j in xmm0.
 * Uses only caller-saved regs/xmm beyond r12/rbx (which caller preserves itself).
 * =================================================================== */
.Lfhat_j:
	mov	%r12, %rax
	sub	$2, %rax
	lea	4(%rax), %rax
	imul	$7, %rax, %rax
	lea	(%rbx,%rax,8), %rax
	movsd	32(%rax), %xmm8    /* p_{j-2} */

	lea	-1(%r12), %rax
	lea	4(%rax), %rax
	imul	$7, %rax, %rax
	lea	(%rbx,%rax,8), %rax
	movsd	32(%rax), %xmm9    /* p_{j-1} */
	movsd	8(%rax), %xmm12    /* u_{j-1} */

	mov	%r12, %rax
	lea	4(%rax), %rax
	imul	$7, %rax, %rax
	lea	(%rbx,%rax,8), %rax
	movsd	32(%rax), %xmm10   /* p_j */
	movsd	40(%rax), %xmm13   /* gamma_j */

	lea	1(%r12), %rax
	lea	4(%rax), %rax
	imul	$7, %rax, %rax
	lea	(%rbx,%rax,8), %rax
	movsd	32(%rax), %xmm11   /* p_{j+1} */
	movsd	8(%rax), %xmm14    /* u_{j+1} */

	lea	2(%r12), %rax
	lea	4(%rax), %rax
	imul	$7, %rax, %rax
	lea	(%rbx,%rax,8), %rax
	movsd	32(%rax), %xmm15   /* p_{j+2} */

	movsd	%xmm11, %xmm0
	subsd	%xmm9, %xmm0
	andpd	.Lfabs_mask(%rip), %xmm0
	movsd	%xmm0, LOC_hDp(%rbp)

	movsd	%xmm15, %xmm1
	subsd	%xmm8, %xmm1
	andpd	.Lfabs_mask(%rip), %xmm1
	movsd	.Leta(%rip), %xmm2
	maxsd	%xmm2, %xmm1
	movsd	LOC_hDp(%rbp), %xmm0
	divsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_hB(%rbp)

	movsd	%xmm13, %xmm1
	mulsd	%xmm10, %xmm1
	movsd	LOC_hDp(%rbp), %xmm0
	divsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_hZ(%rbp)

	movsd	.Lc085(%rip), %xmm0
	subsd	LOC_hB(%rbp), %xmm0
	mulsd	.Linv010(%rip), %xmm0
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm0
	movsd	.Lone(%rip), %xmm1
	minsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_hA(%rbp)

	movsd	.Lc075(%rip), %xmm0
	subsd	LOC_hZ(%rbp), %xmm0
	mulsd	.Linv050(%rip), %xmm0
	movsd	.Lone(%rip), %xmm1
	minsd	%xmm1, %xmm0
	movsd	LOC_hA(%rbp), %xmm1
	maxsd	%xmm1, %xmm0
	movsd	%xmm0, LOC_hCand(%rbp)

	movsd	%xmm14, %xmm1
	ucomisd	%xmm12, %xmm1
	jae	.Lfhat_one
	movsd	LOC_hCand(%rbp), %xmm0
	ret
.Lfhat_one:
	movsd	.Lone(%rip), %xmm0
	ret

/* ===================================================================
 * .Lcompute_f_for_C: f_C = min(fhat_{C-1}, fhat_C, fhat_{C+1}).
 * Input LOC_C. Output xmm0. Preserves r12,rbx via save/restore.
 * =================================================================== */
.Lcompute_f_for_C:
	push	%r12
	push	%rbx
	sub	$8, %rsp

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

	add	$8, %rsp
	pop	%rbx
	pop	%r12
	ret

/* ===================================================================
 * .Lweno_recon: inputs via LOC_wQ0..LOC_wQ4 (q-2..q2).
 * Outputs: LOC_wSumP, LOC_wSumM.
 * Uses only stack scratch; no register preservation needed across call
 * besides what caller already handles (uses xmm0-7 freely, no GPR calls).
 * =================================================================== */
.Lweno_recon:
	movsd	LOC_wQ0(%rbp), %xmm0
	movsd	LOC_wQ1(%rbp), %xmm1
	movsd	LOC_wQ2(%rbp), %xmm2
	movsd	LOC_wQ3(%rbp), %xmm3
	movsd	LOC_wQ4(%rbp), %xmm4

	/* P1 */
	movsd	%xmm0, %xmm5
	mulsd	.Lc1_3(%rip), %xmm5
	movsd	%xmm1, %xmm6
	mulsd	.Lcm7_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.Lc11_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, LOC_wP1(%rbp)

	/* P2 */
	movsd	%xmm1, %xmm6
	mulsd	.Lcm1_6(%rip), %xmm6
	movsd	%xmm2, %xmm7
	mulsd	.Lc5_6(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	.Lc1_3(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, LOC_wP2(%rbp)

	/* P3 */
	movsd	%xmm2, %xmm7
	mulsd	.Lc1_3(%rip), %xmm7
	movsd	%xmm3, %xmm5
	mulsd	.Lc5_6(%rip), %xmm5
	addsd	%xmm5, %xmm7
	movsd	%xmm4, %xmm5
	mulsd	.Lcm1_6(%rip), %xmm5
	addsd	%xmm5, %xmm7
	movsd	%xmm7, LOC_wP3(%rbp)

	/* M1 */
	movsd	%xmm0, %xmm5
	mulsd	.Lcm1_6(%rip), %xmm5
	movsd	%xmm1, %xmm6
	mulsd	.Lc5_6(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm2, %xmm6
	mulsd	.Lc1_3(%rip), %xmm6
	addsd	%xmm6, %xmm5
	movsd	%xmm5, LOC_wM1(%rbp)

	/* M2 */
	movsd	%xmm1, %xmm6
	mulsd	.Lc1_3(%rip), %xmm6
	movsd	%xmm2, %xmm7
	mulsd	.Lc5_6(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	.Lcm1_6(%rip), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, LOC_wM2(%rbp)

	/* M3 */
	movsd	%xmm2, %xmm7
	mulsd	.Lc11_6(%rip), %xmm7
	movsd	%xmm3, %xmm5
	mulsd	.Lcm7_6(%rip), %xmm5
	addsd	%xmm5, %xmm7
	movsd	%xmm4, %xmm5
	mulsd	.Lc1_3(%rip), %xmm5
	addsd	%xmm5, %xmm7
	movsd	%xmm7, LOC_wM3(%rbp)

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
	movsd	%xmm5, LOC_wB1(%rbp)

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
	movsd	%xmm5, LOC_wB2(%rbp)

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
	movsd	%xmm5, LOC_wB3(%rbp)

	/* tau5 */
	movsd	LOC_wB1(%rbp), %xmm0
	subsd	LOC_wB3(%rbp), %xmm0
	andpd	.Lfabs_mask(%rip), %xmm0
	movsd	%xmm0, LOC_wTau(%rbp)

	/* alpha+ */
	movsd	LOC_wB1(%rbp), %xmm1
	addsd	.Leps36(%rip), %xmm1
	movsd	LOC_wTau(%rbp), %xmm2
	divsd	%xmm1, %xmm2
	addsd	.Lone(%rip), %xmm2
	mulsd	.Lgp0(%rip), %xmm2
	movsd	%xmm2, LOC_wAP1(%rbp)

	movsd	LOC_wB2(%rbp), %xmm1
	addsd	.Leps36(%rip), %xmm1
	movsd	LOC_wTau(%rbp), %xmm2
	divsd	%xmm1, %xmm2
	addsd	.Lone(%rip), %xmm2
	mulsd	.Lgp1(%rip), %xmm2
	movsd	%xmm2, LOC_wAP2(%rbp)

	movsd	LOC_wB3(%rbp), %xmm1
	addsd	.Leps36(%rip), %xmm1
	movsd	LOC_wTau(%rbp), %xmm2
	divsd	%xmm1, %xmm2
	addsd	.Lone(%rip), %xmm2
	mulsd	.Lgp2(%rip), %xmm2
	movsd	%xmm2, LOC_wAP3(%rbp)

	movsd	LOC_wAP1(%rbp), %xmm0
	addsd	LOC_wAP2(%rbp), %xmm0
	addsd	LOC_wAP3(%rbp), %xmm0
	movsd	%xmm0, LOC_wSumP(%rbp)   /* temp: sum of alphas */

	movsd	LOC_wAP1(%rbp), %xmm0
	divsd	LOC_wSumP(%rbp), %xmm0
	mulsd	LOC_wP1(%rbp), %xmm0
	movsd	%xmm0, %xmm3

	movsd	LOC_wAP2(%rbp), %xmm0
	divsd	LOC_wSumP(%rbp), %xmm0
	mulsd	LOC_wP2(%rbp), %xmm0
	addsd	%xmm0, %xmm3

	movsd	LOC_wAP3(%rbp), %xmm0
	divsd	LOC_wSumP(%rbp), %xmm0
	mulsd	LOC_wP3(%rbp), %xmm0
	addsd	%xmm0, %xmm3
	movsd	%xmm3, LOC_wSumP(%rbp)   /* final sumP */

	/* alpha- */
	movsd	LOC_wB1(%rbp), %xmm1
	addsd	.Leps36(%rip), %xmm1
	movsd	LOC_wTau(%rbp), %xmm2
	divsd	%xmm1, %xmm2
	addsd	.Lone(%rip), %xmm2
	mulsd	.Lgm0(%rip), %xmm2
	movsd	%xmm2, LOC_wAM1(%rbp)

	movsd	LOC_wB2(%rbp), %xmm1
	addsd	.Leps36(%rip), %xmm1
	movsd	LOC_wTau(%rbp), %xmm2
	divsd	%xmm1, %xmm2
	addsd	.Lone(%rip), %xmm2
	mulsd	.Lgm1(%rip), %xmm2
	movsd	%xmm2, LOC_wAM2(%rbp)

	movsd	LOC_wB3(%rbp), %xmm1
	addsd	.Leps36(%rip), %xmm1
	movsd	LOC_wTau(%rbp), %xmm2
	divsd	%xmm1, %xmm2
	addsd	.Lone(%rip), %xmm2
	mulsd	.Lgm2(%rip), %xmm2
	movsd	%xmm2, LOC_wAM3(%rbp)

	movsd	LOC_wAM1(%rbp), %xmm0
	addsd	LOC_wAM2(%rbp), %xmm0
	addsd	LOC_wAM3(%rbp), %xmm0
	movsd	%xmm0, LOC_wSumM(%rbp)   /* sum of alphas (temp) */

	movsd	LOC_wAM1(%rbp), %xmm0
	divsd	LOC_wSumM(%rbp), %xmm0
	mulsd	LOC_wM1(%rbp), %xmm0
	movsd	%xmm0, %xmm5

	movsd	LOC_wAM2(%rbp), %xmm0
	divsd	LOC_wSumM(%rbp), %xmm0
	mulsd	LOC_wM2(%rbp), %xmm0
	addsd	%xmm0, %xmm5

	movsd	LOC_wAM3(%rbp), %xmm0
	divsd	LOC_wSumM(%rbp), %xmm0
	mulsd	LOC_wM3(%rbp), %xmm0
	addsd	%xmm0, %xmm5
	movsd	%xmm5, LOC_wSumM(%rbp)   /* final sumM */

	ret

/* ===================================================================
 * .Lcompute_q_for_C_plus / minus
 * Input: LOC_C. Output written to LOC_Qplus / LOC_Qminus (7 doubles).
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
	movsd	%xmm0, LOC_wQ0(%rbp)
	mov	LOC_ptrm1(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm0
	movsd	%xmm0, LOC_wQ1(%rbp)
	mov	LOC_ptr0(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm0
	movsd	%xmm0, LOC_wQ2(%rbp)
	mov	LOC_ptrp1(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm0
	movsd	%xmm0, LOC_wQ3(%rbp)
	mov	LOC_ptrp2(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm0
	movsd	%xmm0, LOC_wQ4(%rbp)

	call	.Lweno_recon

	mov	LOC_ptr0(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm2  /* q0 */
	movsd	LOC_fC(%rbp), %xmm3

	movsd	LOC_wSumP(%rbp), %xmm0
	mulsd	%xmm3, %xmm0
	movsd	.Lone(%rip), %xmm4
	subsd	%xmm3, %xmm4
	movsd	%xmm2, %xmm6
	mulsd	%xmm4, %xmm6
	addsd	%xmm6, %xmm0           /* qplus candidate */

	movsd	LOC_wSumM(%rbp), %xmm5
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
	movsd	%xmm0, LOC_wQ0(%rbp)
	mov	LOC_ptrm1(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm0
	movsd	%xmm0, LOC_wQ1(%rbp)
	mov	LOC_ptr0(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm0
	movsd	%xmm0, LOC_wQ2(%rbp)
	mov	LOC_ptrp1(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm0
	movsd	%xmm0, LOC_wQ3(%rbp)
	mov	LOC_ptrp2(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm0
	movsd	%xmm0, LOC_wQ4(%rbp)

	call	.Lweno_recon

	mov	LOC_ptr0(%rbp), %rax
	movsd	(%rax,%r15,8), %xmm2
	movsd	LOC_fC(%rbp), %xmm3

	movsd	LOC_wSumP(%rbp), %xmm5
	mulsd	%xmm3, %xmm5
	movsd	.Lone(%rip), %xmm6
	subsd	%xmm3, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	%xmm6, %xmm7
	addsd	%xmm7, %xmm5          /* qplus candidate */

	movsd	LOC_wSumM(%rbp), %xmm0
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
