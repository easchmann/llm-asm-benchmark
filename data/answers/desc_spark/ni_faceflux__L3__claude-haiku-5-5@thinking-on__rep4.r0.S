/* ni_faceflux - face fluxes: flattening, WENO-Z-style reconstruction,
 * HLLC / hybrid HLL Riemann solver, and optional viscosity.
 * x86-64 System V, GNU as, AT&T syntax. SSE2 scalar code only, no calls.
 *
 * Register use inside the face loop:
 *   r12 = f (face index), r13 = n, r14 = q, r15 = shock, rbx = flux,
 *   rbp = hybrid. r9/r10/r11/rax/rcx/rsi/rdi are scratch.
 * All double temporaries live in the stack frame; xmm0 is macro scratch.
 */

	.section .rodata
	.align 8
K_ZERO:    .double 0.0
K_ONE:     .double 1.0
K_TWO:     .double 2.0
K_THREE:   .double 3.0
K_FOUR:    .double 4.0
K_FIVE:    .double 5.0
K_SIX:     .double 6.0
K_SEVEN:   .double 7.0
K_ELEVEN:  .double 11.0
K_HALF:    .double 0.5
K_QUARTER: .double 0.25
K_P1:      .double 0.1
K_P3:      .double 0.3
K_P6:      .double 0.6
K_P75:     .double 0.75
K_P85:     .double 0.85
K_1312:    .double 1.0833333333333333
K_TINY36:  .double 1e-36
K_TINY99:  .double 1e-99

/* ---------------- frame layout (byte offsets from %rsp) ---------------- */

	.set __slot, 0

	.macro DEF name, cnt
	.set \name, __slot
	.set __slot, __slot + 8*\cnt
	.endm

	DEF o_tiny, 1
	DEF o_smd, 1
	DEF o_smp, 1
	DEF o_cvisc, 1
	DEF o_nu, 1
	DEF OFF_COEF, 2
	DEF o_cd, 1
	DEF o_cb, 1
	DEF o_cz, 1
	DEF o_cfk, 1
	DEF OFF_WR, 14
	DEF OFF_WL, 14
	DEF OFF_LS, 7
	DEF OFF_RS, 7
	DEF OFF_UL, 5
	DEF OFF_UR, 5
	DEF OFF_FL, 5
	DEF OFF_FR, 5
	DEF OFF_FX, 5
	DEF OFF_STAR, 5
	DEF OFF_VA, 5
	DEF OFF_VB, 5
	DEF o_cl, 1
	DEF o_cr, 1
	DEF o_SL, 1
	DEF o_SR, 1
	DEF o_mL, 1
	DEF o_mR, 1
	DEF o_qs, 1
	DEF o_ps, 1
	DEF o_ss, 1
	DEF o_kk, 1
	DEF o_dd, 1
	DEF o_srsl, 1
	DEF o_ds, 1
	DEF o_s0, 1
	DEF o_s1, 1
	DEF o_s2, 1
	DEF o_s3, 1
	DEF o_s4, 1
	DEF o_a1, 1
	DEF o_a2, 1
	DEF o_q1, 1
	DEF o_sq1, 1
	DEF o_a3, 1
	DEF o_a4, 1
	DEF o_a5, 1
	DEF o_q2, 1
	DEF o_sq2, 1
	DEF o_g1, 1
	DEF o_g2, 1
	DEF o_b1, 1
	DEF o_a6, 1
	DEF o_a7, 1
	DEF o_u1, 1
	DEF o_su1, 1
	DEF o_u2, 1
	DEF o_su2, 1
	DEF o_g3, 1
	DEF o_g4, 1
	DEF o_b2, 1
	DEF o_a8, 1
	DEF o_a9, 1
	DEF o_w1, 1
	DEF o_sw1, 1
	DEF o_a10, 1
	DEF o_a11, 1
	DEF o_a12, 1
	DEF o_w2, 1
	DEF o_sw2, 1
	DEF o_g5, 1
	DEF o_g6, 1
	DEF o_b3, 1
	DEF o_td, 1
	DEF o_tn, 1
	DEF o_tau, 1
	DEF o_dn1, 1
	DEF o_dn2, 1
	DEF o_dn3, 1
	DEF o_r1, 1
	DEF o_r2, 1
	DEF o_r3, 1
	DEF o_c1, 1
	DEF o_c2, 1
	DEF o_c3, 1
	DEF o_wr1, 1
	DEF o_wr2, 1
	DEF o_wr3, 1
	DEF o_wrs, 1
	DEF o_wl1, 1
	DEF o_wl2, 1
	DEF o_wl3, 1
	DEF o_wls, 1
	DEF o_x1, 1
	DEF o_x2, 1
	DEF o_x3, 1
	DEF o_x4, 1
	DEF o_x5, 1
	DEF o_rr0, 1
	DEF o_rr1, 1
	DEF o_rr2, 1
	DEF o_p1, 1
	DEF o_p2, 1
	DEF o_p3, 1
	DEF o_p4, 1
	DEF o_p5, 1
	DEF o_rv, 1
	DEF o_ll0, 1
	DEF o_ll1, 1
	DEF o_ll2, 1
	DEF o_lv, 1
	DEF o_omc, 1
	DEF o_rm1, 1
	DEF o_rm2, 1
	DEF o_mrv, 1
	DEF o_lm1, 1
	DEF o_lm2, 1
	DEF o_mlv, 1
	DEF o_d1, 1
	DEF o_d2, 1
	DEF o_pr, 1

	.set FRAMESIZE, ((__slot + 15) / 16) * 16 + 8

/* ---------------- macros (no commas inside operand arguments) ---------------- */

	/* d = a op b, with a and b, d slots */
	.macro OPS op, a, b, d
	movsd \a(%rsp), %xmm0
	\op \b(%rsp), %xmm0
	movsd %xmm0, \d(%rsp)
	.endm

	/* d = a op kc, with a slot and kc constant */
	.macro OPC op, a, kc, d
	movsd \a(%rsp), %xmm0
	\op \kc(%rip), %xmm0
	movsd %xmm0, \d(%rsp)
	.endm

	/* d = kc op b, with kc constant and b slot */
	.macro OPK op, kc, b, d
	movsd \kc(%rip), %xmm0
	\op \b(%rsp), %xmm0
	movsd %xmm0, \d(%rsp)
	.endm

	/* sound speed, conserved vector, physical flux of one side.
	   st = state base slot (7 doubles), uc = conserved base, fl = flux base */
	.macro SIDE st, uc, fl, cs
	movsd \st+40(%rsp), %xmm0
	mulsd \st+32(%rsp), %xmm0
	divsd \st+0(%rsp), %xmm0
	sqrtsd %xmm0, %xmm0
	movsd %xmm0, \cs(%rsp)
	movsd \st+0(%rsp), %xmm0
	movsd %xmm0, \uc+0(%rsp)
	movsd \st+8(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, \uc+8(%rsp)
	movsd \st+16(%rsp), %xmm2
	mulsd %xmm0, %xmm2
	movsd %xmm2, \uc+16(%rsp)
	movsd \st+24(%rsp), %xmm3
	mulsd %xmm0, %xmm3
	movsd %xmm3, \uc+24(%rsp)
	movsd \st+8(%rsp), %xmm4
	mulsd %xmm4, %xmm4
	movsd \st+16(%rsp), %xmm5
	mulsd %xmm5, %xmm5
	addsd %xmm5, %xmm4
	movsd \st+24(%rsp), %xmm5
	mulsd %xmm5, %xmm5
	addsd %xmm5, %xmm4
	mulsd %xmm0, %xmm4
	mulsd K_HALF(%rip), %xmm4
	addsd \st+48(%rsp), %xmm4
	movsd %xmm4, \uc+32(%rsp)
	movsd \uc+8(%rsp), %xmm1
	movsd %xmm1, \fl+0(%rsp)
	mulsd \st+8(%rsp), %xmm1
	addsd \st+32(%rsp), %xmm1
	movsd %xmm1, \fl+8(%rsp)
	movsd \uc+16(%rsp), %xmm2
	mulsd \st+8(%rsp), %xmm2
	movsd %xmm2, \fl+16(%rsp)
	movsd \uc+24(%rsp), %xmm3
	mulsd \st+8(%rsp), %xmm3
	movsd %xmm3, \fl+24(%rsp)
	movsd \uc+32(%rsp), %xmm4
	addsd \st+32(%rsp), %xmm4
	mulsd \st+8(%rsp), %xmm4
	movsd %xmm4, \fl+32(%rsp)
	.endm

	/* HLLC star state of one side, with S taken from o_ss */
	.macro STARC st, uc
	movsd o_ss(%rsp), %xmm0
	subsd \st+8(%rsp), %xmm0
	movsd %xmm0, o_kk(%rsp)
	movsd o_ss(%rsp), %xmm1
	subsd o_qs(%rsp), %xmm1
	movsd %xmm1, o_dd(%rsp)
	divsd %xmm1, %xmm0
	movsd \st+0(%rsp), %xmm2
	mulsd %xmm0, %xmm2
	movsd %xmm2, OFF_STAR+0(%rsp)
	movsd %xmm2, %xmm3
	mulsd o_qs(%rsp), %xmm3
	movsd %xmm3, OFF_STAR+8(%rsp)
	movsd %xmm2, %xmm3
	mulsd \st+16(%rsp), %xmm3
	movsd %xmm3, OFF_STAR+16(%rsp)
	movsd %xmm2, %xmm3
	mulsd \st+24(%rsp), %xmm3
	movsd %xmm3, OFF_STAR+24(%rsp)
	movsd \uc+32(%rsp), %xmm4
	mulsd o_kk(%rsp), %xmm4
	movsd o_ps(%rsp), %xmm5
	mulsd o_qs(%rsp), %xmm5
	addsd %xmm5, %xmm4
	movsd \st+32(%rsp), %xmm5
	mulsd \st+8(%rsp), %xmm5
	subsd %xmm5, %xmm4
	divsd o_dd(%rsp), %xmm4
	movsd %xmm4, OFF_STAR+32(%rsp)
	.endm

	/* viscosity conserved vector from q cell at base register \bas */
	.macro VCONS bas, out
	movsd 0(\bas), %xmm0
	movsd %xmm0, \out+0(%rsp)
	movsd 8(\bas), %xmm1
	mulsd %xmm0, %xmm1
	movsd %xmm1, \out+8(%rsp)
	movsd 16(\bas), %xmm2
	mulsd %xmm0, %xmm2
	movsd %xmm2, \out+16(%rsp)
	movsd 24(\bas), %xmm3
	mulsd %xmm0, %xmm3
	movsd %xmm3, \out+24(%rsp)
	movsd 8(\bas), %xmm4
	mulsd %xmm4, %xmm4
	movsd 16(\bas), %xmm5
	mulsd %xmm5, %xmm5
	addsd %xmm5, %xmm4
	movsd 24(\bas), %xmm5
	mulsd %xmm5, %xmm5
	addsd %xmm5, %xmm4
	mulsd %xmm0, %xmm4
	mulsd K_HALF(%rip), %xmm4
	addsd 48(\bas), %xmm4
	movsd %xmm4, \out+32(%rsp)
	.endm

/* ---------------- entry ---------------- */

	.text
	.globl ni_faceflux
	.type ni_faceflux, @function
ni_faceflux:
	pushq %rbx
	pushq %rbp
	pushq %r12
	pushq %r13
	pushq %r14
	pushq %r15
	subq $FRAMESIZE, %rsp

	movq %rdi, %r13            /* n */
	movq %rsi, %r14            /* q */
	movq %rdx, %r15            /* shock */
	movq %rcx, %rbp            /* hybrid */
	movq %r8, %rbx             /* flux */
	movsd %xmm0, o_tiny(%rsp)
	movsd %xmm1, o_smd(%rsp)
	movsd %xmm2, o_smp(%rsp)
	movsd %xmm3, o_cvisc(%rsp)
	xorl %r12d, %r12d          /* f = 0 */

.Lface:
	/* ---- step 1: flattening coefficient for cell f-1 (k=0) and f (k=1) ---- */
	xorl %r9d, %r9d
.Lcoef_loop:
	leaq 2(%r12,%r9), %rax     /* rax = &q[cell c][0], c = f-1+k, index c+3 */
	imulq $56, %rax, %rax
	addq %r14, %rax

	movsd 88(%rax), %xmm0      /* p[c+1] */
	subsd -24(%rax), %xmm0     /* - p[c-1] */
	xorpd %xmm1, %xmm1
	subsd %xmm0, %xmm1
	maxsd %xmm1, %xmm0         /* d = |p[c+1]-p[c-1]| */
	movsd %xmm0, o_cd(%rsp)

	movsd 144(%rax), %xmm2     /* p[c+2] */
	subsd -80(%rax), %xmm2     /* - p[c-2] */
	xorpd %xmm3, %xmm3
	subsd %xmm2, %xmm3
	maxsd %xmm3, %xmm2         /* |p[c+2]-p[c-2]| */
	maxsd K_TINY99(%rip), %xmm2
	divsd %xmm2, %xmm0         /* b = d / max(.,1e-99) */
	movsd %xmm0, o_cb(%rsp)

	movsd 32(%rax), %xmm1      /* p[c] */
	mulsd 40(%rax), %xmm1      /* gamma[c] * p[c] */
	movsd o_cd(%rsp), %xmm0
	divsd %xmm1, %xmm0         /* z = d / (gamma p) */
	movsd %xmm0, o_cz(%rsp)

	movsd 64(%rax), %xmm0      /* u[c+1] */
	comisd 8(%rax), %xmm0      /* vs u[c] */
	jae .Lcoef_one
	movsd K_P85(%rip), %xmm0
	subsd o_cb(%rsp), %xmm0
	divsd K_P1(%rip), %xmm0
	maxsd K_ZERO(%rip), %xmm0
	minsd K_ONE(%rip), %xmm0   /* A = clamp((0.85-b)/0.10, 0, 1) */
	movsd K_P75(%rip), %xmm1
	subsd o_cz(%rsp), %xmm1
	divsd K_HALF(%rip), %xmm1
	minsd K_ONE(%rip), %xmm1   /* B = min((0.75-z)/0.50, 1) */
	maxsd %xmm1, %xmm0         /* coef = max(A, B) */
	jmp .Lcoef_store
.Lcoef_one:
	movsd K_ONE(%rip), %xmm0
.Lcoef_store:
	movsd %xmm0, OFF_COEF(%rsp,%r9,8)
	incq %r9
	cmpq $2, %r9
	jl .Lcoef_loop

	/* ---- step 2: reconstruction of cell f-1 (k=0) and f (k=1) ---- */
	xorl %r9d, %r9d
.Lrec_k:
	leaq 2(%r12,%r9), %rax
	imulq $56, %rax, %rax
	addq %r14, %rax
	movsd OFF_COEF(%rsp,%r9,8), %xmm0
	movsd %xmm0, o_cfk(%rsp)
	xorl %r10d, %r10d
.Lrec_v:
	leaq (%rax,%r10,8), %rsi   /* rsi -> q[c][v] = s2 */
	movsd -112(%rsi), %xmm0
	movsd %xmm0, o_s0(%rsp)
	movsd -56(%rsi), %xmm0
	movsd %xmm0, o_s1(%rsp)
	movsd (%rsi), %xmm0
	movsd %xmm0, o_s2(%rsp)
	movsd 56(%rsi), %xmm0
	movsd %xmm0, o_s3(%rsp)
	movsd 112(%rsi), %xmm0
	movsd %xmm0, o_s4(%rsp)

	/* beta_1 */
	OPC mulsd, o_s1, K_TWO, o_a1
	OPS subsd, o_s0, o_a1, o_a2
	OPS addsd, o_a2, o_s2, o_q1
	OPS mulsd, o_q1, o_q1, o_sq1
	OPC mulsd, o_s1, K_FOUR, o_a3
	OPC mulsd, o_s2, K_THREE, o_a4
	OPS subsd, o_s0, o_a3, o_a5
	OPS addsd, o_a5, o_a4, o_q2
	OPS mulsd, o_q2, o_q2, o_sq2
	OPC mulsd, o_sq1, K_1312, o_g1
	OPC mulsd, o_sq2, K_QUARTER, o_g2
	OPS addsd, o_g1, o_g2, o_b1

	/* beta_2 */
	OPC mulsd, o_s2, K_TWO, o_a6
	OPS subsd, o_s1, o_a6, o_a7
	OPS addsd, o_a7, o_s3, o_u1
	OPS mulsd, o_u1, o_u1, o_su1
	OPS subsd, o_s1, o_s3, o_u2
	OPS mulsd, o_u2, o_u2, o_su2
	OPC mulsd, o_su1, K_1312, o_g3
	OPC mulsd, o_su2, K_QUARTER, o_g4
	OPS addsd, o_g3, o_g4, o_b2

	/* beta_3 */
	OPC mulsd, o_s3, K_TWO, o_a8
	OPS subsd, o_s2, o_a8, o_a9
	OPS addsd, o_a9, o_s4, o_w1
	OPS mulsd, o_w1, o_w1, o_sw1
	OPC mulsd, o_s2, K_THREE, o_a10
	OPC mulsd, o_s3, K_FOUR, o_a11
	OPS subsd, o_a10, o_a11, o_a12
	OPS addsd, o_a12, o_s4, o_w2
	OPS mulsd, o_w2, o_w2, o_sw2
	OPC mulsd, o_sw1, K_1312, o_g5
	OPC mulsd, o_sw2, K_QUARTER, o_g6
	OPS addsd, o_g5, o_g6, o_b3

	/* tau and nonlinear weights c_k */
	OPS subsd, o_b1, o_b3, o_td
	OPK subsd, K_ZERO, o_td, o_tn
	OPS maxsd, o_td, o_tn, o_tau
	OPC addsd, o_b1, K_TINY36, o_dn1
	OPS divsd, o_tau, o_dn1, o_r1
	OPK addsd, K_ONE, o_r1, o_c1
	OPC addsd, o_b2, K_TINY36, o_dn2
	OPS divsd, o_tau, o_dn2, o_r2
	OPK addsd, K_ONE, o_r2, o_c2
	OPC addsd, o_b3, K_TINY36, o_dn3
	OPS divsd, o_tau, o_dn3, o_r3
	OPK addsd, K_ONE, o_r3, o_c3

	/* right-face value */
	OPC mulsd, o_c1, K_P1, o_wr1
	OPC mulsd, o_c2, K_P6, o_wr2
	OPC mulsd, o_c3, K_P3, o_wr3
	OPS addsd, o_wr1, o_wr2, o_wrs
	OPS addsd, o_wrs, o_wr3, o_wrs

	OPC mulsd, o_s0, K_TWO, o_x1
	OPC mulsd, o_s1, K_SEVEN, o_x2
	OPC mulsd, o_s2, K_ELEVEN, o_x3
	OPS subsd, o_x1, o_x2, o_x4
	OPS addsd, o_x4, o_x3, o_x5
	OPC divsd, o_x5, K_SIX, o_rr0

	OPC mulsd, o_s2, K_FIVE, o_x1
	OPS subsd, o_x1, o_s1, o_x2
	OPC mulsd, o_s3, K_TWO, o_x3
	OPS addsd, o_x2, o_x3, o_x4
	OPC divsd, o_x4, K_SIX, o_rr1

	OPC mulsd, o_s2, K_TWO, o_x1
	OPC mulsd, o_s3, K_FIVE, o_x2
	OPS addsd, o_x1, o_x2, o_x3
	OPS subsd, o_x3, o_s4, o_x4
	OPC divsd, o_x4, K_SIX, o_rr2

	OPS mulsd, o_wr1, o_rr0, o_p1
	OPS mulsd, o_wr2, o_rr1, o_p2
	OPS mulsd, o_wr3, o_rr2, o_p3
	OPS addsd, o_p1, o_p2, o_p4
	OPS addsd, o_p4, o_p3, o_p5
	OPS divsd, o_p5, o_wrs, o_rv

	/* left-face value */
	OPC mulsd, o_c1, K_P3, o_wl1
	OPC mulsd, o_c2, K_P6, o_wl2
	OPC mulsd, o_c3, K_P1, o_wl3
	OPS addsd, o_wl1, o_wl2, o_wls
	OPS addsd, o_wls, o_wl3, o_wls

	OPC mulsd, o_s1, K_FIVE, o_x1
	OPS subsd, o_x1, o_s0, o_x2
	OPC mulsd, o_s2, K_TWO, o_x3
	OPS addsd, o_x2, o_x3, o_x4
	OPC divsd, o_x4, K_SIX, o_ll0

	OPC mulsd, o_s1, K_TWO, o_x1
	OPC mulsd, o_s2, K_FIVE, o_x2
	OPS addsd, o_x1, o_x2, o_x3
	OPS subsd, o_x3, o_s3, o_x4
	OPC divsd, o_x4, K_SIX, o_ll1

	OPC mulsd, o_s2, K_ELEVEN, o_x1
	OPC mulsd, o_s3, K_SEVEN, o_x2
	OPS subsd, o_x1, o_x2, o_x3
	OPC mulsd, o_s4, K_TWO, o_x4
	OPS addsd, o_x3, o_x4, o_x5
	OPC divsd, o_x5, K_SIX, o_ll2

	OPS mulsd, o_wl1, o_ll0, o_p1
	OPS mulsd, o_wl2, o_ll1, o_p2
	OPS mulsd, o_wl3, o_ll2, o_p3
	OPS addsd, o_p1, o_p2, o_p4
	OPS addsd, o_p4, o_p3, o_p5
	OPS divsd, o_p5, o_wls, o_lv

	/* mix with cell value using flattening coefficient */
	OPK subsd, K_ONE, o_cfk, o_omc
	OPS mulsd, o_cfk, o_rv, o_rm1
	OPS mulsd, o_omc, o_s2, o_rm2
	OPS addsd, o_rm1, o_rm2, o_mrv
	OPS mulsd, o_cfk, o_lv, o_lm1
	OPS mulsd, o_omc, o_s2, o_lm2
	OPS addsd, o_lm1, o_lm2, o_mlv

	/* monotonicity: if (R - s2)(s2 - L) <= 0 then both become s2 */
	OPS subsd, o_mrv, o_s2, o_d1
	OPS subsd, o_s2, o_mlv, o_d2
	OPS mulsd, o_d1, o_d2, o_pr
	movsd o_pr(%rsp), %xmm0
	comisd K_ZERO(%rip), %xmm0
	ja .Lrec_keep
	movsd o_s2(%rsp), %xmm0
	movsd %xmm0, o_mrv(%rsp)
	movsd %xmm0, o_mlv(%rsp)
.Lrec_keep:

	/* store WR[k][v], WL[k][v] */
	imulq $56, %r9, %r11
	leaq (%r11,%r10,8), %r11
	movsd o_mrv(%rsp), %xmm0
	movsd %xmm0, OFF_WR(%rsp,%r11)
	movsd o_mlv(%rsp), %xmm0
	movsd %xmm0, OFF_WL(%rsp,%r11)

	incq %r10
	cmpq $7, %r10
	jl .Lrec_v
	incq %r9
	cmpq $2, %r9
	jl .Lrec_k

	/* ---- step 3: face states, density/pressure floors ---- */
	xorl %r10d, %r10d
.Lcpy:
	movq OFF_WR(%rsp,%r10,8), %rax          /* WR[0][v]: right face of cell f-1 */
	movq %rax, OFF_LS(%rsp,%r10,8)
	movq OFF_WL+56(%rsp,%r10,8), %rax       /* WL[1][v]: left face of cell f */
	movq %rax, OFF_RS(%rsp,%r10,8)
	incq %r10
	cmpq $7, %r10
	jl .Lcpy

	movsd OFF_LS+0(%rsp), %xmm0
	maxsd o_smd(%rsp), %xmm0
	movsd %xmm0, OFF_LS+0(%rsp)
	movsd OFF_LS+32(%rsp), %xmm0
	maxsd o_smp(%rsp), %xmm0
	movsd %xmm0, OFF_LS+32(%rsp)
	movsd OFF_RS+0(%rsp), %xmm0
	maxsd o_smd(%rsp), %xmm0
	movsd %xmm0, OFF_RS+0(%rsp)
	movsd OFF_RS+32(%rsp), %xmm0
	maxsd o_smp(%rsp), %xmm0
	movsd %xmm0, OFF_RS+32(%rsp)

	/* zero flux if smallest density or pressure is below tiny */
	movsd OFF_LS+0(%rsp), %xmm0
	minsd OFF_RS+0(%rsp), %xmm0
	minsd OFF_LS+32(%rsp), %xmm0
	minsd OFF_RS+32(%rsp), %xmm0
	comisd o_tiny(%rsp), %xmm0
	jb .Lzero

	/* ---- step 3: Riemann solver ---- */
	SIDE OFF_LS, OFF_UL, OFF_FL, o_cl
	SIDE OFF_RS, OFF_UR, OFF_FR, o_cr

	/* wave speeds */
	movsd OFF_LS+8(%rsp), %xmm0
	subsd o_cl(%rsp), %xmm0
	movsd OFF_RS+8(%rsp), %xmm1
	subsd o_cr(%rsp), %xmm1
	minsd %xmm1, %xmm0
	movsd %xmm0, o_SL(%rsp)
	movsd OFF_LS+8(%rsp), %xmm0
	addsd o_cl(%rsp), %xmm0
	movsd OFF_RS+8(%rsp), %xmm1
	addsd o_cr(%rsp), %xmm1
	maxsd %xmm1, %xmm0
	movsd %xmm0, o_SR(%rsp)

	/* hybrid only if flag set and a neighbouring cell has shock flag */
	testq %rbp, %rbp
	jz .Lhllc
	movq (%r15,%r12,8), %rax           /* shock[f]   : cell f-1 */
	orq 8(%r15,%r12,8), %rax           /* shock[f+1] : cell f   */
	jz .Lhllc

	/* hybrid branch */
	movsd o_SL(%rsp), %xmm0
	comisd K_ZERO(%rip), %xmm0
	ja .Lcopy_FL
	movsd o_SR(%rsp), %xmm0
	comisd K_ZERO(%rip), %xmm0
	jb .Lcopy_FR
	movsd o_SR(%rsp), %xmm0
	mulsd o_SL(%rsp), %xmm0
	movsd %xmm0, o_srsl(%rsp)
	movsd o_SR(%rsp), %xmm0
	subsd o_SL(%rsp), %xmm0
	movsd %xmm0, o_ds(%rsp)
	xorl %r10d, %r10d
.Lhll_loop:
	movsd o_SR(%rsp), %xmm0
	mulsd OFF_FL(%rsp,%r10,8), %xmm0       /* SR*FL */
	movsd o_SL(%rsp), %xmm1
	mulsd OFF_FR(%rsp,%r10,8), %xmm1       /* SL*FR */
	subsd %xmm1, %xmm0
	movsd OFF_UR(%rsp,%r10,8), %xmm2
	subsd OFF_UL(%rsp,%r10,8), %xmm2       /* UR-UL */
	mulsd o_srsl(%rsp), %xmm2
	addsd %xmm2, %xmm0
	divsd o_ds(%rsp), %xmm0
	movsd %xmm0, OFF_FX(%rsp,%r10,8)
	incq %r10
	cmpq $5, %r10
	jl .Lhll_loop
	jmp .Lvisc

	/* HLLC branch */
.Lhllc:
	movsd o_SL(%rsp), %xmm0
	comisd K_ZERO(%rip), %xmm0
	jae .Lcopy_FL
	movsd o_SR(%rsp), %xmm0
	comisd K_ZERO(%rip), %xmm0
	jb .Lcopy_FR

	/* mL, mR, contact speed qs, pressure ps */
	movsd o_SL(%rsp), %xmm0
	subsd OFF_LS+8(%rsp), %xmm0
	mulsd OFF_LS+0(%rsp), %xmm0
	movsd %xmm0, o_mL(%rsp)
	movsd o_SR(%rsp), %xmm0
	subsd OFF_RS+8(%rsp), %xmm0
	mulsd OFF_RS+0(%rsp), %xmm0
	movsd %xmm0, o_mR(%rsp)
	movsd o_mR(%rsp), %xmm0
	mulsd OFF_RS+8(%rsp), %xmm0
	movsd o_mL(%rsp), %xmm1
	mulsd OFF_LS+8(%rsp), %xmm1
	subsd %xmm1, %xmm0
	addsd OFF_LS+32(%rsp), %xmm0
	subsd OFF_RS+32(%rsp), %xmm0
	movsd o_mR(%rsp), %xmm1
	subsd o_mL(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, o_qs(%rsp)
	movsd o_qs(%rsp), %xmm0
	subsd OFF_LS+8(%rsp), %xmm0
	mulsd o_mL(%rsp), %xmm0
	addsd OFF_LS+32(%rsp), %xmm0
	movsd %xmm0, o_ps(%rsp)

	movsd o_qs(%rsp), %xmm0
	comisd K_ZERO(%rip), %xmm0
	jae .Lstar_L
	jmp .Lstar_R

	/* plain copies of a physical flux */
.Lcopy_FL:
	leaq OFF_FL(%rsp), %rsi
	jmp .Lcopy_common
.Lcopy_FR:
	leaq OFF_FR(%rsp), %rsi
.Lcopy_common:
	xorl %r10d, %r10d
.Lcopy_loop:
	movq (%rsi,%r10,8), %rax
	movq %rax, OFF_FX(%rsp,%r10,8)
	incq %r10
	cmpq $5, %r10
	jl .Lcopy_loop
	jmp .Lvisc

	/* zero flux */
.Lzero:
	xorl %eax, %eax
	xorl %r10d, %r10d
.Lzero_loop:
	movq %rax, OFF_FX(%rsp,%r10,8)
	incq %r10
	cmpq $5, %r10
	jl .Lzero_loop
	jmp .Lvisc

	/* star flux from left side (S = SL) */
.Lstar_L:
	movsd o_SL(%rsp), %xmm0
	movsd %xmm0, o_ss(%rsp)
	STARC OFF_LS, OFF_UL
	leaq OFF_FL(%rsp), %rsi
	leaq OFF_UL(%rsp), %rdi
	jmp .Lstar_flux

	/* star flux from right side (S = SR) */
.Lstar_R:
	movsd o_SR(%rsp), %xmm0
	movsd %xmm0, o_ss(%rsp)
	STARC OFF_RS, OFF_UR
	leaq OFF_FR(%rsp), %rsi
	leaq OFF_UR(%rsp), %rdi

.Lstar_flux:
	/* flux = side flux + S (star - side conserved) */
	xorl %r10d, %r10d
.Lsf_loop:
	movsd OFF_STAR(%rsp,%r10,8), %xmm0
	subsd (%rdi,%r10,8), %xmm0
	mulsd o_ss(%rsp), %xmm0
	addsd (%rsi,%r10,8), %xmm0
	movsd %xmm0, OFF_FX(%rsp,%r10,8)
	incq %r10
	cmpq $5, %r10
	jl .Lsf_loop
	jmp .Lvisc

	/* ---- step 4: viscosity (cells f-1 = A and f = B, unreconstructed) ---- */
.Lvisc:
	movsd o_cvisc(%rsp), %xmm0
	ucomisd K_ZERO(%rip), %xmm0
	je .Lfinal
	leaq 2(%r12), %rax
	imulq $56, %rax, %rax
	addq %r14, %rax            /* rax -> cell A */
	leaq 56(%rax), %rcx        /* rcx -> cell B */
	movsd 8(%rax), %xmm0
	subsd 8(%rcx), %xmm0       /* uA - uB */
	xorpd %xmm1, %xmm1
	maxsd %xmm1, %xmm0
	mulsd o_cvisc(%rsp), %xmm0
	movsd %xmm0, o_nu(%rsp)
	VCONS %rax, OFF_VA
	VCONS %rcx, OFF_VB
	xorl %r10d, %r10d
.Lvisc_loop:
	movsd OFF_VA(%rsp,%r10,8), %xmm0
	subsd OFF_VB(%rsp,%r10,8), %xmm0
	mulsd o_nu(%rsp), %xmm0
	addsd OFF_FX(%rsp,%r10,8), %xmm0
	movsd %xmm0, OFF_FX(%rsp,%r10,8)
	incq %r10
	cmpq $5, %r10
	jl .Lvisc_loop

	/* ---- write flux[5f .. 5f+4] ---- */
.Lfinal:
	leaq (%r12,%r12,4), %rax   /* 5f */
	leaq (%rbx,%rax,8), %rdi   /* &flux[5f] */
	xorl %r10d, %r10d
.Lfinal_loop:
	movq OFF_FX(%rsp,%r10,8), %rax
	movq %rax, (%rdi,%r10,8)
	incq %r10
	cmpq $5, %r10
	jl .Lfinal_loop

	incq %r12
	cmpq %r13, %r12
	jle .Lface

	addq $FRAMESIZE, %rsp
	popq %r15
	popq %r14
	popq %r13
	popq %r12
	popq %rbp
	popq %rbx
	ret
	.size ni_faceflux, .-ni_faceflux

	.section .note.GNU-stack,"",@progbits
