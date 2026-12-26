/* call-id: 398148 */
/* void spark_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                     double tiny, double smalldens, double smallpres,
 *                     double cvisc, double *flux)                          */

	.section .rodata
	.align 16
.Labsmask:	.quad 0x7fffffffffffffff, 0x7fffffffffffffff
	.align 8
.Leta:		.double 1e-99
.Leps36:	.double 1e-36
.Lone:		.double 1.0
.Lhalf:		.double 0.5
.L085:		.double 0.85
.L075:		.double 0.75
.Lrc1:		.double 10.0
.Lrc2:		.double 2.0
.L1_3:		.double 0.33333333333333331483
.L7_6:		.double 1.16666666666666674068
.L11_6:		.double 1.83333333333333325932
.L1_6:		.double 0.16666666666666665741
.L5_6:		.double 0.83333333333333337034
.L13_12:	.double 1.08333333333333325932
.L1_4:		.double 0.25
.Lthree:	.double 3.0
.Lfour:		.double 4.0
.Lg01:		.double 0.1
.Lg06:		.double 0.6
.Lg03:		.double 0.3

/* ---- frame layout, all offsets from %r14 (locals base) ---- */
	.set LQP,      0	/* Qp[7]        */
	.set LQM,     64	/* Qm[7]        */
	.set LVL,    128	/* VL[7]        */
	.set LVR,    192	/* VR[7]        */
	.set LPREV,  256	/* prevQp[7]    */
	.set LFR,    320	/* FR[5]        */
	.set LB1,    368	/* beta1        */
	.set LB2,    376	/* beta2        */
	.set LB3,    384	/* beta3        */
	.set LTAU5,  392
	.set LQPLUS, 400
	.set LFC,    408	/* flattener    */
	.set LCELLP, 416	/* cell pointer */
	.set LCL,    424	/* c_L          */
	.set LCR,    432	/* c_R          */
	.set LSL,    440	/* S_L          */
	.set LSR,    448	/* S_R          */
	.set LEL,    456	/* E_L          */
	.set LER,    464	/* E_R          */
	.set LNL,    472	/* N_L          */
	.set LNR,    480	/* N_R          */
	.set LQSTAR, 488	/* q*           */
	.set LPSTAR, 496	/* p*           */
	.set LN,     504	/* n            */
	.set LQ,     512	/* q            */
	.set LSHOCK, 520	/* shock        */
	.set LHYB,   528	/* hybrid       */
	.set LFLUX,  536	/* flux         */
	.set LTINY,  544
	.set LSMD,   552
	.set LSMP,   560
	.set LCVIS,  568
	.set LSIZE,  608

/* state field offsets within a 7-double state */
	.set FRHO,  0
	.set FU,    8
	.set FV,   16
	.set FW,   24
	.set FP,   32
	.set FG,   40
	.set FE,   48

	.text
	.globl spark_faceflux
	.type spark_faceflux, @function
spark_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	/* ftil buffer: n+4 doubles, j=-2..n+1 ; then locals block */
	movq	%rdi, %rax
	addq	$6, %rax
	shlq	$3, %rax
	addq	$LSIZE+64, %rax
	andq	$-32, %rax
	subq	%rax, %rsp
	andq	$-32, %rsp

	movq	%rsp, %r15		/* ftil base: ftil[j] at r15+8*(j+2) */
	movq	%rdi, %rax
	addq	$6, %rax
	shlq	$3, %rax
	addq	$31, %rax
	andq	$-32, %rax
	leaq	(%r15,%rax), %r14	/* locals base */

	movq	%rdi, LN(%r14)
	movq	%rsi, LQ(%r14)
	movq	%rdx, LSHOCK(%r14)
	movq	%rcx, LHYB(%r14)
	movq	%r8,  LFLUX(%r14)
	movsd	%xmm0, LTINY(%r14)
	movsd	%xmm1, LSMD(%r14)
	movsd	%xmm2, LSMP(%r14)
	movsd	%xmm3, LCVIS(%r14)

/* =================== pass 1: flattening f~_j, j=-2..n+1 =================== */
	movq	$-2, %rbx
	movq	LN(%r14), %r13
	incq	%r13			/* jmax = n+1 */
.Lft_loop:
	cmpq	%r13, %rbx
	jg	.Lft_done

	movq	LQ(%r14), %rsi
	imulq	$56, %rbx, %rax
	leaq	224(%rsi,%rax), %rsi	/* -> cell j */

	movsd	56+FP(%rsi), %xmm1	/* p_{j+1} */
	subsd	-56+FP(%rsi), %xmm1	/* - p_{j-1} */
	andpd	.Labsmask(%rip), %xmm1	/* dp = Delta p_j */

	movsd	112+FP(%rsi), %xmm2	/* p_{j+2} */
	subsd	-112+FP(%rsi), %xmm2	/* - p_{j-2} */
	andpd	.Labsmask(%rip), %xmm2
	movsd	.Leta(%rip), %xmm3
	maxsd	%xmm3, %xmm2
	movapd	%xmm1, %xmm0
	divsd	%xmm2, %xmm0		/* b_j */

	movsd	FG(%rsi), %xmm4
	mulsd	FP(%rsi), %xmm4		/* gamma*p */
	movapd	%xmm1, %xmm5
	divsd	%xmm4, %xmm5		/* Z_j */

	movsd	.L085(%rip), %xmm6
	subsd	%xmm0, %xmm6
	mulsd	.Lrc1(%rip), %xmm6
	movsd	.Lone(%rip), %xmm7
	minsd	%xmm7, %xmm6
	xorpd	%xmm8, %xmm8
	maxsd	%xmm8, %xmm6		/* a_j */

	movsd	.L075(%rip), %xmm9
	subsd	%xmm5, %xmm9
	mulsd	.Lrc2(%rip), %xmm9
	minsd	%xmm7, %xmm9
	maxsd	%xmm6, %xmm9		/* f~ candidate */

	movsd	56+FU(%rsi), %xmm10	/* u_{j+1} */
	movsd	-56+FU(%rsi), %xmm11	/* u_{j-1} */
	comisd	%xmm10, %xmm11		/* u_{j-1} > u_{j+1} ? */
	ja	.Lft_store
	movapd	%xmm7, %xmm9		/* else f~ = 1 */
.Lft_store:
	leaq	2(%rbx), %rax
	movsd	%xmm9, (%r15,%rax,8)
	incq	%rbx
	jmp	.Lft_loop
.Lft_done:

/* ============ pass 2: cells C=-1..n, reconstruct + emit face C ============ */
	movq	$-1, %rbx
.Lcell_loop:
	movq	LN(%r14), %rax
	cmpq	%rax, %rbx
	jg	.Lcell_done

	/* f_C = min over ftil[C-1..C+1] */
	leaq	1(%rbx), %rax			/* (C-1)+2 */
	movsd	(%r15,%rax,8), %xmm0
	minsd	8(%r15,%rax,8), %xmm0
	minsd	16(%r15,%rax,8), %xmm0
	movsd	%xmm0, LFC(%r14)

	movq	LQ(%r14), %rsi
	imulq	$56, %rbx, %rax
	leaq	224(%rsi,%rax), %rsi
	movq	%rsi, LCELLP(%r14)

	xorl	%r12d, %r12d
.Lvar_loop:
	movq	LCELLP(%r14), %rsi
	leaq	(%rsi,%r12,8), %rsi

	movsd	-112(%rsi), %xmm12	/* q_{-2} */
	movsd	-56(%rsi),  %xmm13	/* q_{-1} */
	movsd	(%rsi),     %xmm14	/* q_0   */
	movsd	56(%rsi),   %xmm15	/* q_{+1} */
	movsd	112(%rsi),  %xmm11	/* q_{+2} */

	/* beta1 */
	movapd	%xmm13, %xmm0
	addsd	%xmm0, %xmm0
	movapd	%xmm12, %xmm1
	subsd	%xmm0, %xmm1
	addsd	%xmm14, %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.L13_12(%rip), %xmm1
	movapd	%xmm13, %xmm2
	mulsd	.Lfour(%rip), %xmm2
	movapd	%xmm12, %xmm3
	subsd	%xmm2, %xmm3
	movapd	%xmm14, %xmm4
	mulsd	.Lthree(%rip), %xmm4
	addsd	%xmm4, %xmm3
	mulsd	%xmm3, %xmm3
	mulsd	.L1_4(%rip), %xmm3
	addsd	%xmm3, %xmm1
	movsd	%xmm1, LB1(%r14)

	/* beta2 */
	movapd	%xmm14, %xmm0
	addsd	%xmm0, %xmm0
	movapd	%xmm13, %xmm1
	subsd	%xmm0, %xmm1
	addsd	%xmm15, %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.L13_12(%rip), %xmm1
	movapd	%xmm13, %xmm2
	subsd	%xmm15, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	.L1_4(%rip), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, LB2(%r14)

	/* beta3 */
	movapd	%xmm15, %xmm0
	addsd	%xmm0, %xmm0
	movapd	%xmm14, %xmm1
	subsd	%xmm0, %xmm1
	addsd	%xmm11, %xmm1
	mulsd	%xmm1, %xmm1
	mulsd	.L13_12(%rip), %xmm1
	movapd	%xmm14, %xmm2
	mulsd	.Lthree(%rip), %xmm2
	movapd	%xmm15, %xmm3
	mulsd	.Lfour(%rip), %xmm3
	subsd	%xmm3, %xmm2
	addsd	%xmm11, %xmm2
	mulsd	%xmm2, %xmm2
	mulsd	.L1_4(%rip), %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, LB3(%r14)

	/* tau5 */
	movsd	LB1(%r14), %xmm0
	subsd	%xmm1, %xmm0
	andpd	.Labsmask(%rip), %xmm0
	movsd	%xmm0, LTAU5(%r14)

	/* r_k = 1 + tau5/(beta_k + 1e-36) */
	movsd	.Leps36(%rip), %xmm5
	movsd	.Lone(%rip), %xmm6
	movsd	LB1(%r14), %xmm1
	addsd	%xmm5, %xmm1
	movapd	%xmm0, %xmm2
	divsd	%xmm1, %xmm2
	addsd	%xmm6, %xmm2		/* r1 */
	movsd	LB2(%r14), %xmm1
	addsd	%xmm5, %xmm1
	movapd	%xmm0, %xmm3
	divsd	%xmm1, %xmm3
	addsd	%xmm6, %xmm3		/* r2 */
	movsd	LB3(%r14), %xmm1
	addsd	%xmm5, %xmm1
	movapd	%xmm0, %xmm4
	divsd	%xmm1, %xmm4
	addsd	%xmm6, %xmm4		/* r3 */
	/* keep r1,r2,r3 in xmm2,3,4 for both sides */

	/* ---------- plus side ---------- */
	movapd	%xmm2, %xmm7
	mulsd	.Lg01(%rip), %xmm7
	movapd	%xmm3, %xmm8
	mulsd	.Lg06(%rip), %xmm8
	movapd	%xmm4, %xmm9
	mulsd	.Lg03(%rip), %xmm9
	movapd	%xmm7, %xmm10
	addsd	%xmm8, %xmm10
	addsd	%xmm9, %xmm10
	divsd	%xmm10, %xmm7
	divsd	%xmm10, %xmm8
	divsd	%xmm10, %xmm9

	/* P1 */
	movapd	%xmm12, %xmm0
	mulsd	.L1_3(%rip), %xmm0
	movapd	%xmm13, %xmm1
	mulsd	.L7_6(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movapd	%xmm14, %xmm1
	mulsd	.L11_6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	%xmm7, %xmm0
	movapd	%xmm0, %xmm10
	/* P2 */
	movapd	%xmm14, %xmm1
	mulsd	.L5_6(%rip), %xmm1
	movapd	%xmm13, %xmm0
	mulsd	.L1_6(%rip), %xmm0
	subsd	%xmm0, %xmm1
	movapd	%xmm15, %xmm0
	mulsd	.L1_3(%rip), %xmm0
	addsd	%xmm0, %xmm1
	mulsd	%xmm8, %xmm1
	addsd	%xmm1, %xmm10
	/* P3 */
	movapd	%xmm14, %xmm0
	mulsd	.L1_3(%rip), %xmm0
	movapd	%xmm15, %xmm1
	mulsd	.L5_6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movapd	%xmm11, %xmm1
	mulsd	.L1_6(%rip), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm9, %xmm0
	addsd	%xmm0, %xmm10

	movsd	LFC(%r14), %xmm1
	mulsd	%xmm1, %xmm10
	movsd	.Lone(%rip), %xmm0
	subsd	%xmm1, %xmm0
	movapd	%xmm14, %xmm5
	mulsd	%xmm0, %xmm5
	addsd	%xmm5, %xmm10		/* q+ */
	movsd	%xmm10, LQPLUS(%r14)

	/* ---------- minus side ---------- */
	movapd	%xmm2, %xmm7
	mulsd	.Lg03(%rip), %xmm7
	movapd	%xmm3, %xmm8
	mulsd	.Lg06(%rip), %xmm8
	movapd	%xmm4, %xmm9
	mulsd	.Lg01(%rip), %xmm9
	movapd	%xmm7, %xmm10
	addsd	%xmm8, %xmm10
	addsd	%xmm9, %xmm10
	divsd	%xmm10, %xmm7
	divsd	%xmm10, %xmm8
	divsd	%xmm10, %xmm9

	/* M1 = -1/6 q-2 + 5/6 q-1 + 1/3 q0 */
	movapd	%xmm13, %xmm1
	mulsd	.L5_6(%rip), %xmm1
	movapd	%xmm12, %xmm0
	mulsd	.L1_6(%rip), %xmm0
	subsd	%xmm0, %xmm1
	movapd	%xmm14, %xmm0
	mulsd	.L1_3(%rip), %xmm0
	addsd	%xmm0, %xmm1
	mulsd	%xmm7, %xmm1
	movapd	%xmm1, %xmm10
	/* M2 = 1/3 q-1 + 5/6 q0 - 1/6 q1 */
	movapd	%xmm13, %xmm0
	mulsd	.L1_3(%rip), %xmm0
	movapd	%xmm14, %xmm1
	mulsd	.L5_6(%rip), %xmm1
	addsd	%xmm1, %xmm0
	movapd	%xmm15, %xmm1
	mulsd	.L1_6(%rip), %xmm1
	subsd	%xmm1, %xmm0
	mulsd	%xmm8, %xmm0
	addsd	%xmm0, %xmm10
	/* M3 = 11/6 q0 - 7/6 q1 + 1/3 q2 */
	movapd	%xmm14, %xmm0
	mulsd	.L11_6(%rip), %xmm0
	movapd	%xmm15, %xmm1
	mulsd	.L7_6(%rip), %xmm1
	subsd	%xmm1, %xmm0
	movapd	%xmm11, %xmm1
	mulsd	.L1_3(%rip), %xmm1
	addsd	%xmm1, %xmm0
	mulsd	%xmm9, %xmm0
	addsd	%xmm0, %xmm10

	movsd	LFC(%r14), %xmm1
	mulsd	%xmm1, %xmm10
	movsd	.Lone(%rip), %xmm0
	subsd	%xmm1, %xmm0
	movapd	%xmm14, %xmm5
	mulsd	%xmm0, %xmm5
	addsd	%xmm5, %xmm10		/* q- */

	/* monotonicity check */
	movsd	LQPLUS(%r14), %xmm3
	movapd	%xmm3, %xmm0
	subsd	%xmm14, %xmm0
	movapd	%xmm14, %xmm1
	subsd	%xmm10, %xmm1
	mulsd	%xmm1, %xmm0
	xorpd	%xmm2, %xmm2
	comisd	%xmm2, %xmm0		/* prod > 0 ? */
	ja	.Lmono_ok
	movapd	%xmm14, %xmm3
	movapd	%xmm14, %xmm10
.Lmono_ok:
	movsd	%xmm3,  LQP(%r14,%r12,8)
	movsd	%xmm10, LQM(%r14,%r12,8)

	incq	%r12
	cmpq	$7, %r12
	jb	.Lvar_loop

	/* ------- emit face C (only for C >= 0) ------- */
	testq	%rbx, %rbx
	js	.Lno_face

	xorl	%r12d, %r12d
.Lcopy_loop:
	movsd	LPREV(%r14,%r12,8), %xmm0
	movsd	%xmm0, LVL(%r14,%r12,8)
	movsd	LQM(%r14,%r12,8), %xmm0
	movsd	%xmm0, LVR(%r14,%r12,8)
	incq	%r12
	cmpq	$7, %r12
	jb	.Lcopy_loop

	/* floors on density and pressure */
	movsd	LSMD(%r14), %xmm0
	movsd	LVL+FRHO(%r14), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, LVL+FRHO(%r14)
	movsd	LVR+FRHO(%r14), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, LVR+FRHO(%r14)
	movsd	LSMP(%r14), %xmm0
	movsd	LVL+FP(%r14), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, LVL+FP(%r14)
	movsd	LVR+FP(%r14), %xmm1
	maxsd	%xmm0, %xmm1
	movsd	%xmm1, LVR+FP(%r14)

	/* ---- zero-flux test ---- */
	movsd	LTINY(%r14), %xmm7
	xorpd	%xmm6, %xmm6
	movsd	LVL+FRHO(%r14), %xmm0
	comisd	%xmm6, %xmm0
	jbe	.Lzt1
	comisd	%xmm0, %xmm7
	ja	.Lzeroflux
.Lzt1:
	movsd	LVL+FP(%r14), %xmm0
	comisd	%xmm6, %xmm0
	jbe	.Lzt2
	comisd	%xmm0, %xmm7
	ja	.Lzeroflux
.Lzt2:
	movsd	LVR+FRHO(%r14), %xmm0
	comisd	%xmm6, %xmm0
	jbe	.Lzt3
	comisd	%xmm0, %xmm7
	ja	.Lzeroflux
.Lzt3:
	movsd	LVR+FP(%r14), %xmm0
	comisd	%xmm6, %xmm0
	jbe	.Lrie
	comisd	%xmm0, %xmm7
	ja	.Lzeroflux

.Lrie:
	/* sound speeds */
	movsd	LVL+FG(%r14), %xmm0
	mulsd	LVL+FP(%r14), %xmm0
	divsd	LVL+FRHO(%r14), %xmm0
	sqrtsd	%xmm0, %xmm0
	movsd	%xmm0, LCL(%r14)
	movsd	LVR+FG(%r14), %xmm1
	mulsd	LVR+FP(%r14), %xmm1
	divsd	LVR+FRHO(%r14), %xmm1
	sqrtsd	%xmm1, %xmm1
	movsd	%xmm1, LCR(%r14)

	/* S_L, S_R */
	movsd	LVL+FU(%r14), %xmm2
	movsd	LVR+FU(%r14), %xmm3
	movapd	%xmm2, %xmm4
	subsd	%xmm0, %xmm4
	movapd	%xmm3, %xmm5
	subsd	%xmm1, %xmm5
	minsd	%xmm5, %xmm4
	movsd	%xmm4, LSL(%r14)
	movapd	%xmm2, %xmm5
	addsd	%xmm0, %xmm5
	movapd	%xmm3, %xmm6
	addsd	%xmm1, %xmm6
	maxsd	%xmm6, %xmm5
	movsd	%xmm5, LSR(%r14)

	/* E_L */
	movsd	LVL+FU(%r14), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	LVL+FV(%r14), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	LVL+FW(%r14), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	LVL+FRHO(%r14), %xmm0
	mulsd	.Lhalf(%rip), %xmm0
	addsd	LVL+FE(%r14), %xmm0
	movsd	%xmm0, LEL(%r14)
	/* E_R */
	movsd	LVR+FU(%r14), %xmm0
	mulsd	%xmm0, %xmm0
	movsd	LVR+FV(%r14), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movsd	LVR+FW(%r14), %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	LVR+FRHO(%r14), %xmm0
	mulsd	.Lhalf(%rip), %xmm0
	addsd	LVR+FE(%r14), %xmm0
	movsd	%xmm0, LER(%r14)

	/* N_L, N_R */
	movsd	LSL(%r14), %xmm0
	subsd	LVL+FU(%r14), %xmm0
	movsd	%xmm0, LNL(%r14)
	movsd	LSR(%r14), %xmm1
	subsd	LVR+FU(%r14), %xmm1
	movsd	%xmm1, LNR(%r14)

	/* q* */
	movsd	LVR+FRHO(%r14), %xmm2
	mulsd	LVR+FU(%r14), %xmm2
	mulsd	%xmm1, %xmm2
	movsd	LVL+FRHO(%r14), %xmm3
	mulsd	LVL+FU(%r14), %xmm3
	mulsd	%xmm0, %xmm3
	subsd	%xmm3, %xmm2
	addsd	LVL+FP(%r14), %xmm2
	subsd	LVR+FP(%r14), %xmm2
	movsd	LVR+FRHO(%r14), %xmm4
	mulsd	%xmm1, %xmm4
	movsd	LVL+FRHO(%r14), %xmm5
	mulsd	%xmm0, %xmm5
	subsd	%xmm5, %xmm4
	divsd	%xmm4, %xmm2
	movsd	%xmm2, LQSTAR(%r14)

	/* p* = rhoL NL (q* - uL) + pL */
	movapd	%xmm2, %xmm6
	subsd	LVL+FU(%r14), %xmm6
	mulsd	LVL+FRHO(%r14), %xmm6
	mulsd	%xmm0, %xmm6
	addsd	LVL+FP(%r14), %xmm6
	movsd	%xmm6, LPSTAR(%r14)

	/* hybrid? */
	cmpq	$0, LHYB(%r14)
	je	.Lhllc
	movq	LSHOCK(%r14), %rsi
	cmpq	$0, (%rsi,%rbx,8)	/* shock[(C-1)+1] */
	jne	.Lhll
	cmpq	$0, 8(%rsi,%rbx,8)	/* shock[C+1] */
	jne	.Lhll

.Lhllc:
	movsd	LSL(%r14), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.LFL			/* S_L >= 0 */
	movsd	LQSTAR(%r14), %xmm2
	comisd	%xmm1, %xmm2
	jae	.LstarL			/* q* >= 0 */
	movsd	LSR(%r14), %xmm3
	comisd	%xmm1, %xmm3
	jae	.LstarR			/* S_R >= 0 */
	jmp	.LFR

/* ---- plain F_L / F_R ---- */
.LFL:
	leaq	LVL(%r14), %rsi
	movsd	LEL(%r14), %xmm7
	jmp	.LmakeF
.LFR:
	leaq	LVR(%r14), %rsi
	movsd	LER(%r14), %xmm7
.LmakeF:
	movsd	FRHO(%rsi), %xmm0
	movsd	FU(%rsi), %xmm1
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2		/* rho u */
	movsd	%xmm2, LFR+0(%r14)
	movapd	%xmm2, %xmm3
	mulsd	%xmm1, %xmm3
	addsd	FP(%rsi), %xmm3
	movsd	%xmm3, LFR+8(%r14)
	movapd	%xmm2, %xmm3
	mulsd	FV(%rsi), %xmm3
	movsd	%xmm3, LFR+16(%r14)
	movapd	%xmm2, %xmm3
	mulsd	FW(%rsi), %xmm3
	movsd	%xmm3, LFR+24(%r14)
	movapd	%xmm7, %xmm3
	addsd	FP(%rsi), %xmm3
	mulsd	%xmm1, %xmm3
	movsd	%xmm3, LFR+32(%r14)
	jmp	.Lrie_done

/* ---- F_s + S_s (U*_s - U_s) ---- */
.LstarL:
	leaq	LVL(%r14), %rsi
	movsd	LEL(%r14), %xmm7
	movsd	LNL(%r14), %xmm8
	movsd	LSL(%r14), %xmm9
	jmp	.LmakeStar
.LstarR:
	leaq	LVR(%r14), %rsi
	movsd	LER(%r14), %xmm7
	movsd	LNR(%r14), %xmm8
	movsd	LSR(%r14), %xmm9
.LmakeStar:
	movapd	%xmm9, %xmm10
	subsd	LQSTAR(%r14), %xmm10	/* D */
	movsd	FRHO(%rsi), %xmm11
	mulsd	%xmm8, %xmm11
	divsd	%xmm10, %xmm11		/* k = rho N / D */

	movsd	FRHO(%rsi), %xmm0
	movsd	FU(%rsi), %xmm1
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2		/* rho u */

	/* mass */
	movapd	%xmm11, %xmm3
	subsd	%xmm0, %xmm3
	mulsd	%xmm9, %xmm3
	addsd	%xmm2, %xmm3
	movsd	%xmm3, LFR+0(%r14)
	/* x-mom */
	movapd	%xmm11, %xmm3
	mulsd	LQSTAR(%r14), %xmm3
	subsd	%xmm2, %xmm3
	mulsd	%xmm9, %xmm3
	movapd	%xmm2, %xmm4
	mulsd	%xmm1, %xmm4
	addsd	FP(%rsi), %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, LFR+8(%r14)
	/* y-mom */
	movapd	%xmm11, %xmm3
	mulsd	FV(%rsi), %xmm3
	movapd	%xmm0, %xmm4
	mulsd	FV(%rsi), %xmm4
	subsd	%xmm4, %xmm3
	mulsd	%xmm9, %xmm3
	movapd	%xmm2, %xmm4
	mulsd	FV(%rsi), %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, LFR+16(%r14)
	/* z-mom */
	movapd	%xmm11, %xmm3
	mulsd	FW(%rsi), %xmm3
	movapd	%xmm0, %xmm4
	mulsd	FW(%rsi), %xmm4
	subsd	%xmm4, %xmm3
	mulsd	%xmm9, %xmm3
	movapd	%xmm2, %xmm4
	mulsd	FW(%rsi), %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, LFR+24(%r14)
	/* energy */
	movapd	%xmm7, %xmm3
	mulsd	%xmm8, %xmm3		/* E N */
	movsd	LPSTAR(%r14), %xmm4
	mulsd	LQSTAR(%r14), %xmm4
	addsd	%xmm4, %xmm3
	movsd	FP(%rsi), %xmm4
	mulsd	%xmm1, %xmm4
	subsd	%xmm4, %xmm3
	divsd	%xmm10, %xmm3		/* U*_E */
	subsd	%xmm7, %xmm3
	mulsd	%xmm9, %xmm3
	movapd	%xmm7, %xmm4
	addsd	FP(%rsi), %xmm4
	mulsd	%xmm1, %xmm4
	addsd	%xmm4, %xmm3
	movsd	%xmm3, LFR+32(%r14)
	jmp	.Lrie_done

/* ---- hybrid HLL path ---- */
.Lhll:
	movsd	LSL(%r14), %xmm0
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.LFL			/* S_L > 0 */
	movsd	LSR(%r14), %xmm2
	comisd	%xmm1, %xmm2
	jb	.LFR			/* S_R < 0 */

	movsd	LSL(%r14), %xmm13
	movsd	LSR(%r14), %xmm14
	movapd	%xmm14, %xmm15
	subsd	%xmm13, %xmm15		/* S_R - S_L */

	xorl	%r12d, %r12d
.Lhll_loop:
	/* left F,U into xmm8,xmm9 */
	leaq	LVL(%r14), %rsi
	movsd	LEL(%r14), %xmm7
	movsd	FRHO(%rsi), %xmm0
	movsd	FU(%rsi), %xmm1
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	cmpq	$0, %r12
	jne	.Lhl1
	movapd	%xmm2, %xmm8
	movapd	%xmm0, %xmm9
	jmp	.Lhll_r
.Lhl1:	cmpq	$1, %r12
	jne	.Lhl2
	movapd	%xmm2, %xmm8
	mulsd	%xmm1, %xmm8
	addsd	FP(%rsi), %xmm8
	movapd	%xmm2, %xmm9
	jmp	.Lhll_r
.Lhl2:	cmpq	$2, %r12
	jne	.Lhl3
	movapd	%xmm2, %xmm8
	mulsd	FV(%rsi), %xmm8
	movapd	%xmm0, %xmm9
	mulsd	FV(%rsi), %xmm9
	jmp	.Lhll_r
.Lhl3:	cmpq	$3, %r12
	jne	.Lhl4
	movapd	%xmm2, %xmm8
	mulsd	FW(%rsi), %xmm8
	movapd	%xmm0, %xmm9
	mulsd	FW(%rsi), %xmm9
	jmp	.Lhll_r
.Lhl4:
	movapd	%xmm7, %xmm8
	addsd	FP(%rsi), %xmm8
	mulsd	%xmm1, %xmm8
	movapd	%xmm7, %xmm9
.Lhll_r:
	/* right F,U into xmm10,xmm11 */
	leaq	LVR(%r14), %rsi
	movsd	LER(%r14), %xmm7
	movsd	FRHO(%rsi), %xmm0
	movsd	FU(%rsi), %xmm1
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2
	cmpq	$0, %r12
	jne	.Lhr1
	movapd	%xmm2, %xmm10
	movapd	%xmm0, %xmm11
	jmp	.Lhll_c
.Lhr1:	cmpq	$1, %r12
	jne	.Lhr2
	movapd	%xmm2, %xmm10
	mulsd	%xmm1, %xmm10
	addsd	FP(%rsi), %xmm10
	movapd	%xmm2, %xmm11
	jmp	.Lhll_c
.Lhr2:	cmpq	$2, %r12
	jne	.Lhr3
	movapd	%xmm2, %xmm10
	mulsd	FV(%rsi), %xmm10
	movapd	%xmm0, %xmm11
	mulsd	FV(%rsi), %xmm11
	jmp	.Lhll_c
.Lhr3:	cmpq	$3, %r12
	jne	.Lhr4
	movapd	%xmm2, %xmm10
	mulsd	FW(%rsi), %xmm10
	movapd	%xmm0, %xmm11
	mulsd	FW(%rsi), %xmm11
	jmp	.Lhll_c
.Lhr4:
	movapd	%xmm7, %xmm10
	addsd	FP(%rsi), %xmm10
	mulsd	%xmm1, %xmm10
	movapd	%xmm7, %xmm11
.Lhll_c:
	movapd	%xmm14, %xmm0
	mulsd	%xmm8, %xmm0		/* S_R F_L */
	movapd	%xmm13, %xmm1
	mulsd	%xmm10, %xmm1		/* S_L F_R */
	subsd	%xmm1, %xmm0
	movapd	%xmm11, %xmm1
	subsd	%xmm9, %xmm1		/* U_R - U_L */
	mulsd	%xmm13, %xmm1
	mulsd	%xmm14, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm15, %xmm0
	movsd	%xmm0, LFR(%r14,%r12,8)
	incq	%r12
	cmpq	$5, %r12
	jb	.Lhll_loop
	jmp	.Lrie_done

.Lzeroflux:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, LFR+0(%r14)
	movsd	%xmm0, LFR+8(%r14)
	movsd	%xmm0, LFR+16(%r14)
	movsd	%xmm0, LFR+24(%r14)
	movsd	%xmm0, LFR+32(%r14)

.Lrie_done:
	/* ---- artificial viscosity from unreconstructed cells A=C-1, B=C ---- */
	movq	LQ(%r14), %rsi
	imulq	$56, %rbx, %rax
	leaq	224(%rsi,%rax), %rsi	/* cell C  = B */
	leaq	-56(%rsi), %rdi		/* cell C-1 = A */

	movsd	FU(%rdi), %xmm12
	subsd	FU(%rsi), %xmm12
	xorpd	%xmm1, %xmm1
	maxsd	%xmm1, %xmm12
	mulsd	LCVIS(%r14), %xmm12	/* nu */

	/* E^v_A */
	movsd	FU(%rdi), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	FV(%rdi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	FW(%rdi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	FRHO(%rdi), %xmm1
	mulsd	.Lhalf(%rip), %xmm1
	addsd	FE(%rdi), %xmm1
	movapd	%xmm1, %xmm13
	/* E^v_B */
	movsd	FU(%rsi), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	FV(%rsi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	movsd	FW(%rsi), %xmm2
	mulsd	%xmm2, %xmm2
	addsd	%xmm2, %xmm1
	mulsd	FRHO(%rsi), %xmm1
	mulsd	.Lhalf(%rip), %xmm1
	addsd	FE(%rsi), %xmm1
	movapd	%xmm1, %xmm14

	/* mass: nu*(rho_A - rho_B) */
	movsd	FRHO(%rdi), %xmm4
	subsd	FRHO(%rsi), %xmm4
	mulsd	%xmm12, %xmm4
	addsd	LFR+0(%r14), %xmm4
	movsd	%xmm4, LFR+0(%r14)
	/* x-momentum: nu*(rho_A u_A - rho_B u_B) */
	movsd	FRHO(%rdi), %xmm4
	mulsd	FU(%rdi), %xmm4
	movsd	FRHO(%rsi), %xmm5
	mulsd	FU(%rsi), %xmm5
	subsd	%xmm5, %xmm4
	mulsd	%xmm12, %xmm4
	addsd	LFR+8(%r14), %xmm4
	movsd	%xmm4, LFR+8(%r14)
	/* y-momentum: nu*(rho_A v_A - rho_B v_B) */
	movsd	FRHO(%rdi), %xmm4
	mulsd	FV(%rdi), %xmm4
	movsd	FRHO(%rsi), %xmm5
	mulsd	FV(%rsi), %xmm5
	subsd	%xmm5, %xmm4
	mulsd	%xmm12, %xmm4
	addsd	LFR+16(%r14), %xmm4
	movsd	%xmm4, LFR+16(%r14)
	/* z-momentum: nu*(rho_A w_A - rho_B w_B) */
	movsd	FRHO(%rdi), %xmm4
	mulsd	FW(%rdi), %xmm4
	movsd	FRHO(%rsi), %xmm5
	mulsd	FW(%rsi), %xmm5
	subsd	%xmm5, %xmm4
	mulsd	%xmm12, %xmm4
	addsd	LFR+24(%r14), %xmm4
	movsd	%xmm4, LFR+24(%r14)
	/* energy: nu*(E^v_A - E^v_B) */
	movapd	%xmm13, %xmm4
	subsd	%xmm14, %xmm4
	mulsd	%xmm12, %xmm4
	addsd	LFR+32(%r14), %xmm4
	movsd	%xmm4, LFR+32(%r14)

	/* store flux[5*C .. 5*C+4] */
	movq	LFLUX(%r14), %rdi
	imulq	$40, %rbx, %rax
	addq	%rax, %rdi
	movsd	LFR+0(%r14), %xmm0
	movsd	%xmm0, (%rdi)
	movsd	LFR+8(%r14), %xmm0
	movsd	%xmm0, 8(%rdi)
	movsd	LFR+16(%r14), %xmm0
	movsd	%xmm0, 16(%rdi)
	movsd	LFR+24(%r14), %xmm0
	movsd	%xmm0, 24(%rdi)
	movsd	LFR+32(%r14), %xmm0
	movsd	%xmm0, 32(%rdi)

.Lno_face:
	/* prevQp <- Qp */
	xorl	%r12d, %r12d
.Lsave_loop:
	movsd	LQP(%r14,%r12,8), %xmm0
	movsd	%xmm0, LPREV(%r14,%r12,8)
	incq	%r12
	cmpq	$7, %r12
	jb	.Lsave_loop

	incq	%rbx
	jmp	.Lcell_loop

.Lcell_done:
	leaq	-40(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size spark_faceflux, .-spark_faceflux
	.section .note.GNU-stack,"",@progbits
