/* ni_faceflux: face fluxes along x of a compressible-flow solver
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres,
 *                  double cvisc, double *flux)
 *
 * rdi=n  rsi=q  rdx=shock  rcx=hybrid
 * xmm0=tiny xmm1=smalldens xmm2=smallpres xmm3=cvisc  r8=flux
 *
 * x86-64 System V, GNU as, AT&T syntax, SSE2/AVX/AVX2 only (no AVX-512, no FMA).
 */

/* ------------------------- stack frame layout ------------------------- */
	.set	S_VL,    0	/* plus-state of cell f-1 (7 doubles)        */
	.set	S_VR,    56	/* minus-state of cell f   (7 doubles)       */
	.set	S_NEWVL, 112	/* plus-state of cell f    (7 doubles)       */
	.set	S_FL,    168	/* F_L (5)                                   */
	.set	S_FR,    208	/* F_R (5)                                   */
	.set	S_UL,    248	/* U_L (5)                                   */
	.set	S_UR,    288	/* U_R (5)                                   */
	.set	S_WA,    328	/* W_A (5)  viscosity                        */
	.set	S_WB,    368	/* W_B (5)                                   */
	.set	S_TINY,  408
	.set	S_SD,    416
	.set	S_SP,    424
	.set	S_CV,    432
	.set	S_SL,    440
	.set	S_SR,    448
	.set	S_QS,    456
	.set	S_PS,    464
	.set	S_FC,    472
	.set	S_OMF,   480
	.set	S_EL,    488
	.set	S_ER,    496
	.set	S_NLV,   504
	.set	S_NRV,   512
	.set	S_US,    520	/* U*_s (5)                                  */
	.set	FRAME,   584

/* -------- build E_s, U_s, F_s from a 7-component state on stack ------- */
	.macro	MKSTATE V, U, F, E
	vmovsd	\V+8(%rsp), %xmm0		/* u  */
	vmovsd	\V+16(%rsp), %xmm1		/* v  */
	vmovsd	\V+24(%rsp), %xmm2		/* w  */
	vmovsd	\V+0(%rsp), %xmm5		/* rho */
	vmulsd	%xmm0, %xmm0, %xmm3
	vmulsd	%xmm1, %xmm1, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm2, %xmm2, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3		/* |u|^2 */
	vmulsd	%xmm5, %xmm3, %xmm3
	vmulsd	.LHALF(%rip), %xmm3, %xmm3
	vaddsd	\V+48(%rsp), %xmm3, %xmm3	/* E = 0.5 rho |u|^2 + eps */
	vmovsd	%xmm3, \E(%rsp)
	vmovsd	%xmm5, \U+0(%rsp)
	vmulsd	%xmm5, %xmm0, %xmm6		/* m = rho u */
	vmovsd	%xmm6, \U+8(%rsp)
	vmulsd	%xmm5, %xmm1, %xmm7
	vmovsd	%xmm7, \U+16(%rsp)
	vmulsd	%xmm5, %xmm2, %xmm7
	vmovsd	%xmm7, \U+24(%rsp)
	vmovsd	%xmm3, \U+32(%rsp)
	vmovsd	%xmm6, \F+0(%rsp)
	vmulsd	%xmm0, %xmm6, %xmm7
	vaddsd	\V+32(%rsp), %xmm7, %xmm7
	vmovsd	%xmm7, \F+8(%rsp)
	vmulsd	%xmm1, %xmm6, %xmm7
	vmovsd	%xmm7, \F+16(%rsp)
	vmulsd	%xmm2, %xmm6, %xmm7
	vmovsd	%xmm7, \F+24(%rsp)
	vaddsd	\V+32(%rsp), %xmm3, %xmm7
	vmulsd	%xmm0, %xmm7, %xmm7
	vmovsd	%xmm7, \F+32(%rsp)
	.endm

/* ---- F = F_s + S_s (U*_s - U_s), written to (%r12) ------------------- */
	.macro	STARFLUX V, U, F, E, S, NV
	vmovsd	\V+0(%rsp), %xmm4
	vmulsd	\NV(%rsp), %xmm4, %xmm4		/* rho N */
	vmovsd	\S(%rsp), %xmm5
	vsubsd	S_QS(%rsp), %xmm5, %xmm5	/* D = S - q* */
	vdivsd	%xmm5, %xmm4, %xmm4		/* k = rho N / D */
	vmovsd	%xmm4, S_US+0(%rsp)
	vmulsd	S_QS(%rsp), %xmm4, %xmm6
	vmovsd	%xmm6, S_US+8(%rsp)
	vmulsd	\V+16(%rsp), %xmm4, %xmm6
	vmovsd	%xmm6, S_US+16(%rsp)
	vmulsd	\V+24(%rsp), %xmm4, %xmm6
	vmovsd	%xmm6, S_US+24(%rsp)
	vmovsd	\E(%rsp), %xmm6
	vmulsd	\NV(%rsp), %xmm6, %xmm6		/* E N */
	vmovsd	S_PS(%rsp), %xmm7
	vmulsd	S_QS(%rsp), %xmm7, %xmm7	/* p* q* */
	vaddsd	%xmm7, %xmm6, %xmm6
	vmovsd	\V+32(%rsp), %xmm7
	vmulsd	\V+8(%rsp), %xmm7, %xmm7	/* p u */
	vsubsd	%xmm7, %xmm6, %xmm6
	vdivsd	%xmm5, %xmm6, %xmm6
	vmovsd	%xmm6, S_US+32(%rsp)
	vmovsd	\S(%rsp), %xmm0
	xorl	%r9d, %r9d
7:	vmovsd	S_US(%rsp,%r9), %xmm1
	vsubsd	\U(%rsp,%r9), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	\F(%rsp,%r9), %xmm1, %xmm1
	vmovsd	%xmm1, (%r12,%r9)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	7b
	.endm

/* ---- W_C = (rho, rho u, rho v, rho w, E) of a raw cell --------------- */
	.macro	MKW C, O
	vmovsd	8(\C), %xmm2
	vmovsd	16(\C), %xmm3
	vmovsd	24(\C), %xmm4
	vmovsd	(\C), %xmm7
	vmulsd	%xmm2, %xmm2, %xmm5
	vmulsd	%xmm3, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm4, %xmm4, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm7, %xmm5, %xmm5
	vmulsd	.LHALF(%rip), %xmm5, %xmm5
	vaddsd	48(\C), %xmm5, %xmm5
	vmovsd	%xmm7, \O+0(%rsp)
	vmulsd	%xmm7, %xmm2, %xmm2
	vmovsd	%xmm2, \O+8(%rsp)
	vmulsd	%xmm7, %xmm3, %xmm3
	vmovsd	%xmm3, \O+16(%rsp)
	vmulsd	%xmm7, %xmm4, %xmm4
	vmovsd	%xmm4, \O+24(%rsp)
	vmovsd	%xmm5, \O+32(%rsp)
	.endm

	.text
	.globl	ni_faceflux
	.type	ni_faceflux, @function
ni_faceflux:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	subq	$FRAME, %rsp

	vmovsd	%xmm0, S_TINY(%rsp)
	vmovsd	%xmm1, S_SD(%rsp)
	vmovsd	%xmm2, S_SP(%rsp)
	vmovsd	%xmm3, S_CV(%rsp)

	movq	$-1, %rbx			/* cell index f = -1 .. n */

.Lcell:
	imulq	$56, %rbx, %rax
	addq	%rsi, %rax
	addq	$168, %rax			/* rax = &q[7*(f+3)] */

/* ---------------------------- flattening ----------------------------- */
	vmovsd	88(%rax), %xmm0			/* p_{f+1} */
	vsubsd	-24(%rax), %xmm0, %xmm0		/* - p_{f-1} */
	vandpd	.LABS(%rip), %xmm0, %xmm0	/* dp */
	vmovsd	144(%rax), %xmm1		/* p_{f+2} */
	vsubsd	-80(%rax), %xmm1, %xmm1		/* - p_{f-2} */
	vandpd	.LABS(%rip), %xmm1, %xmm1
	vmaxsd	.LETA(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm1		/* b */
	vmovsd	40(%rax), %xmm2			/* gamma */
	vmulsd	32(%rax), %xmm2, %xmm2		/* gamma p */
	vdivsd	%xmm2, %xmm0, %xmm2		/* Z */
	vmovsd	.LC085(%rip), %xmm3
	vsubsd	%xmm1, %xmm3, %xmm3
	vdivsd	.LD1(%rip), %xmm3, %xmm3	/* (0.85-b)/(0.85-0.75) */
	vminsd	.LONE(%rip), %xmm3, %xmm3
	vxorpd	%xmm4, %xmm4, %xmm4
	vmaxsd	%xmm4, %xmm3, %xmm3		/* a */
	vmovsd	.LONE(%rip), %xmm5
	vmovsd	64(%rax), %xmm6			/* u_{f+1} */
	vcomisd	8(%rax), %xmm6			/* u_{f+1} vs u_f */
	jae	1f
	vmovsd	.LC075(%rip), %xmm5
	vsubsd	%xmm2, %xmm5, %xmm5
	vmulsd	.LC2(%rip), %xmm5, %xmm5	/* (0.75-Z)/(0.75-0.25) */
	vminsd	.LONE(%rip), %xmm5, %xmm5
	vmaxsd	%xmm3, %xmm5, %xmm5
1:	vmovsd	%xmm5, S_FC(%rsp)
	vmovsd	.LONE(%rip), %xmm7
	vsubsd	%xmm5, %xmm7, %xmm7
	vmovsd	%xmm7, S_OMF(%rsp)

/* ------------------- WENO reconstruction of cell f ------------------- */
	xorl	%r10d, %r10d
.Lvar:
	vmovsd	-112(%rax,%r10), %xmm0		/* q_{-2} */
	vmovsd	-56(%rax,%r10), %xmm1		/* q_{-1} */
	vmovsd	(%rax,%r10), %xmm2		/* q_0   */
	vmovsd	56(%rax,%r10), %xmm3		/* q_{1} */
	vmovsd	112(%rax,%r10), %xmm4		/* q_{2} */

	/* P1 */
	vmulsd	.LC13(%rip), %xmm0, %xmm5
	vmulsd	.LC76(%rip), %xmm1, %xmm14
	vsubsd	%xmm14, %xmm5, %xmm5
	vmulsd	.LC116(%rip), %xmm2, %xmm14
	vaddsd	%xmm14, %xmm5, %xmm5
	/* P2 */
	vmulsd	.LC56(%rip), %xmm2, %xmm6
	vmulsd	.LC16(%rip), %xmm1, %xmm14
	vsubsd	%xmm14, %xmm6, %xmm6
	vmulsd	.LC13(%rip), %xmm3, %xmm14
	vaddsd	%xmm14, %xmm6, %xmm6
	/* P3 */
	vmulsd	.LC13(%rip), %xmm2, %xmm7
	vmulsd	.LC56(%rip), %xmm3, %xmm14
	vaddsd	%xmm14, %xmm7, %xmm7
	vmulsd	.LC16(%rip), %xmm4, %xmm14
	vsubsd	%xmm14, %xmm7, %xmm7
	/* M1 */
	vmulsd	.LC56(%rip), %xmm1, %xmm8
	vmulsd	.LC16(%rip), %xmm0, %xmm14
	vsubsd	%xmm14, %xmm8, %xmm8
	vmulsd	.LC13(%rip), %xmm2, %xmm14
	vaddsd	%xmm14, %xmm8, %xmm8
	/* M2 */
	vmulsd	.LC13(%rip), %xmm1, %xmm9
	vmulsd	.LC56(%rip), %xmm2, %xmm14
	vaddsd	%xmm14, %xmm9, %xmm9
	vmulsd	.LC16(%rip), %xmm3, %xmm14
	vsubsd	%xmm14, %xmm9, %xmm9
	/* M3 */
	vmulsd	.LC116(%rip), %xmm2, %xmm10
	vmulsd	.LC76(%rip), %xmm3, %xmm14
	vsubsd	%xmm14, %xmm10, %xmm10
	vmulsd	.LC13(%rip), %xmm4, %xmm14
	vaddsd	%xmm14, %xmm10, %xmm10
	/* beta1 */
	vaddsd	%xmm1, %xmm1, %xmm14		/* 2 q_{-1} */
	vsubsd	%xmm14, %xmm0, %xmm11
	vaddsd	%xmm2, %xmm11, %xmm11
	vmulsd	%xmm11, %xmm11, %xmm11
	vmulsd	.LC1312(%rip), %xmm11, %xmm11
	vaddsd	%xmm14, %xmm14, %xmm15		/* 4 q_{-1} */
	vsubsd	%xmm15, %xmm0, %xmm15
	vmulsd	.LC3(%rip), %xmm2, %xmm14
	vaddsd	%xmm14, %xmm15, %xmm15
	vmulsd	%xmm15, %xmm15, %xmm15
	vmulsd	.LC025(%rip), %xmm15, %xmm15
	vaddsd	%xmm15, %xmm11, %xmm11
	/* beta2 */
	vaddsd	%xmm2, %xmm2, %xmm14
	vsubsd	%xmm14, %xmm1, %xmm12
	vaddsd	%xmm3, %xmm12, %xmm12
	vmulsd	%xmm12, %xmm12, %xmm12
	vmulsd	.LC1312(%rip), %xmm12, %xmm12
	vsubsd	%xmm3, %xmm1, %xmm15
	vmulsd	%xmm15, %xmm15, %xmm15
	vmulsd	.LC025(%rip), %xmm15, %xmm15
	vaddsd	%xmm15, %xmm12, %xmm12
	/* beta3 */
	vaddsd	%xmm3, %xmm3, %xmm14		/* 2 q_1 */
	vsubsd	%xmm14, %xmm2, %xmm13
	vaddsd	%xmm4, %xmm13, %xmm13
	vmulsd	%xmm13, %xmm13, %xmm13
	vmulsd	.LC1312(%rip), %xmm13, %xmm13
	vmulsd	.LC3(%rip), %xmm2, %xmm15	/* 3 q_0 */
	vaddsd	%xmm14, %xmm14, %xmm14		/* 4 q_1 */
	vsubsd	%xmm14, %xmm15, %xmm15
	vaddsd	%xmm4, %xmm15, %xmm15
	vmulsd	%xmm15, %xmm15, %xmm15
	vmulsd	.LC025(%rip), %xmm15, %xmm15
	vaddsd	%xmm15, %xmm13, %xmm13
	/* tau5 */
	vsubsd	%xmm13, %xmm11, %xmm14
	vandpd	.LABS(%rip), %xmm14, %xmm14
	/* c_k = 1 + tau5/(beta_k + 1e-36) */
	vaddsd	.LCEPS(%rip), %xmm11, %xmm11
	vdivsd	%xmm11, %xmm14, %xmm11
	vaddsd	.LONE(%rip), %xmm11, %xmm11
	vaddsd	.LCEPS(%rip), %xmm12, %xmm12
	vdivsd	%xmm12, %xmm14, %xmm12
	vaddsd	.LONE(%rip), %xmm12, %xmm12
	vaddsd	.LCEPS(%rip), %xmm13, %xmm13
	vdivsd	%xmm13, %xmm14, %xmm13
	vaddsd	.LONE(%rip), %xmm13, %xmm13
	/* plus side */
	vmulsd	.LC01(%rip), %xmm11, %xmm0	/* a1 = 0.1 c1 */
	vmulsd	.LC06(%rip), %xmm12, %xmm1	/* a2 = 0.6 c2 */
	vmulsd	.LC03(%rip), %xmm13, %xmm3	/* a3 = 0.3 c3 */
	vaddsd	%xmm1, %xmm0, %xmm14
	vaddsd	%xmm3, %xmm14, %xmm14
	vmulsd	%xmm0, %xmm5, %xmm15
	vmulsd	%xmm1, %xmm6, %xmm4
	vaddsd	%xmm4, %xmm15, %xmm15
	vmulsd	%xmm3, %xmm7, %xmm4
	vaddsd	%xmm4, %xmm15, %xmm15
	vdivsd	%xmm14, %xmm15, %xmm5		/* q+ raw */
	/* minus side */
	vmulsd	.LC03(%rip), %xmm11, %xmm0	/* 0.3 c1 */
	vmulsd	.LC01(%rip), %xmm13, %xmm3	/* 0.1 c3 */
	vaddsd	%xmm1, %xmm0, %xmm14
	vaddsd	%xmm3, %xmm14, %xmm14
	vmulsd	%xmm0, %xmm8, %xmm15
	vmulsd	%xmm1, %xmm9, %xmm4
	vaddsd	%xmm4, %xmm15, %xmm15
	vmulsd	%xmm3, %xmm10, %xmm4
	vaddsd	%xmm4, %xmm15, %xmm15
	vdivsd	%xmm14, %xmm15, %xmm6		/* q- raw */
	/* flattening blend */
	vmovsd	S_FC(%rsp), %xmm0
	vmovsd	S_OMF(%rsp), %xmm1
	vmulsd	%xmm1, %xmm2, %xmm3		/* (1-f) q_0 */
	vmulsd	%xmm0, %xmm5, %xmm5
	vaddsd	%xmm3, %xmm5, %xmm5
	vmulsd	%xmm0, %xmm6, %xmm6
	vaddsd	%xmm3, %xmm6, %xmm6
	/* monotonicity check */
	vsubsd	%xmm2, %xmm5, %xmm7
	vsubsd	%xmm6, %xmm2, %xmm8
	vmulsd	%xmm8, %xmm7, %xmm7
	vxorpd	%xmm8, %xmm8, %xmm8
	vcomisd	%xmm8, %xmm7
	ja	2f
	vmovapd	%xmm2, %xmm5
	vmovapd	%xmm2, %xmm6
2:	vmovsd	%xmm5, S_NEWVL(%rsp,%r10)
	vmovsd	%xmm6, S_VR(%rsp,%r10)
	addq	$8, %r10
	cmpq	$56, %r10
	jb	.Lvar

	testq	%rbx, %rbx
	js	.Lcopyback			/* f = -1: only prime V_L */

/* ------------------------- face f: V_L / V_R ------------------------- */
	imulq	$40, %rbx, %r12
	addq	%r8, %r12			/* &flux[5*f] */
	leaq	-56(%rax), %r13			/* raw cell A = f-1 */

	vmovsd	S_VL+0(%rsp), %xmm0
	vmaxsd	S_SD(%rsp), %xmm0, %xmm0
	vmovsd	%xmm0, S_VL+0(%rsp)
	vmovsd	S_VL+32(%rsp), %xmm1
	vmaxsd	S_SP(%rsp), %xmm1, %xmm1
	vmovsd	%xmm1, S_VL+32(%rsp)
	vmovsd	S_VR+0(%rsp), %xmm2
	vmaxsd	S_SD(%rsp), %xmm2, %xmm2
	vmovsd	%xmm2, S_VR+0(%rsp)
	vmovsd	S_VR+32(%rsp), %xmm3
	vmaxsd	S_SP(%rsp), %xmm3, %xmm3
	vmovsd	%xmm3, S_VR+32(%rsp)

	vmovsd	S_TINY(%rsp), %xmm4
	vcomisd	%xmm4, %xmm0
	jb	.Lzero
	vcomisd	%xmm4, %xmm1
	jb	.Lzero
	vcomisd	%xmm4, %xmm2
	jb	.Lzero
	vcomisd	%xmm4, %xmm3
	jb	.Lzero

	MKSTATE	S_VL, S_UL, S_FL, S_EL
	MKSTATE	S_VR, S_UR, S_FR, S_ER

	/* sound speeds and signal speeds */
	vmovsd	S_VL+40(%rsp), %xmm0
	vmulsd	S_VL+32(%rsp), %xmm0, %xmm0
	vdivsd	S_VL+0(%rsp), %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm0		/* c_L */
	vmovsd	S_VR+40(%rsp), %xmm1
	vmulsd	S_VR+32(%rsp), %xmm1, %xmm1
	vdivsd	S_VR+0(%rsp), %xmm1, %xmm1
	vsqrtsd	%xmm1, %xmm1, %xmm1		/* c_R */
	vmovsd	S_VL+8(%rsp), %xmm2
	vmovsd	S_VR+8(%rsp), %xmm3
	vsubsd	%xmm0, %xmm2, %xmm4
	vsubsd	%xmm1, %xmm3, %xmm5
	vminsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, S_SL(%rsp)
	vaddsd	%xmm0, %xmm2, %xmm6
	vaddsd	%xmm1, %xmm3, %xmm7
	vmaxsd	%xmm7, %xmm6, %xmm6
	vmovsd	%xmm6, S_SR(%rsp)

	/* q*, p* */
	vmovsd	S_SR(%rsp), %xmm0
	vsubsd	S_VR+8(%rsp), %xmm0, %xmm0	/* N_R */
	vmovsd	%xmm0, S_NRV(%rsp)
	vmovsd	S_SL(%rsp), %xmm1
	vsubsd	S_VL+8(%rsp), %xmm1, %xmm1	/* N_L */
	vmovsd	%xmm1, S_NLV(%rsp)
	vmovsd	S_UR+8(%rsp), %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vmovsd	S_UL+8(%rsp), %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3
	vsubsd	%xmm3, %xmm2, %xmm2
	vaddsd	S_VL+32(%rsp), %xmm2, %xmm2
	vsubsd	S_VR+32(%rsp), %xmm2, %xmm2
	vmovsd	S_VR+0(%rsp), %xmm4
	vmulsd	%xmm0, %xmm4, %xmm4
	vmovsd	S_VL+0(%rsp), %xmm5
	vmulsd	%xmm1, %xmm5, %xmm5		/* rho_L N_L */
	vsubsd	%xmm5, %xmm4, %xmm4
	vdivsd	%xmm4, %xmm2, %xmm2		/* q* */
	vmovsd	%xmm2, S_QS(%rsp)
	vsubsd	S_VL+8(%rsp), %xmm2, %xmm6
	vmulsd	%xmm5, %xmm6, %xmm6
	vaddsd	S_VL+32(%rsp), %xmm6, %xmm6
	vmovsd	%xmm6, S_PS(%rsp)		/* p* */

	testq	%rcx, %rcx
	jz	.Lhllc
	movq	(%rdx,%rbx,8), %r9		/* shock_A */
	orq	8(%rdx,%rbx,8), %r9		/* shock_B */
	jz	.Lhllc

/* --------------------------- hybrid HLL ------------------------------ */
	vmovsd	S_SL(%rsp), %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vcomisd	%xmm1, %xmm0
	ja	.LcopyFL			/* S_L > 0 */
	vmovsd	S_SR(%rsp), %xmm2
	vcomisd	%xmm1, %xmm2
	jb	.LcopyFR			/* S_R < 0 */
	vsubsd	%xmm0, %xmm2, %xmm3		/* S_R - S_L */
	vmulsd	%xmm0, %xmm2, %xmm4		/* S_R S_L   */
	xorl	%r9d, %r9d
3:	vmovsd	S_FL(%rsp,%r9), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	S_FR(%rsp,%r9), %xmm6
	vmulsd	%xmm0, %xmm6, %xmm6
	vsubsd	%xmm6, %xmm5, %xmm5
	vmovsd	S_UR(%rsp,%r9), %xmm7
	vsubsd	S_UL(%rsp,%r9), %xmm7, %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7
	vaddsd	%xmm7, %xmm5, %xmm5
	vdivsd	%xmm3, %xmm5, %xmm5
	vmovsd	%xmm5, (%r12,%r9)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	3b
	jmp	.Lvisc

/* ------------------------------ HLLC --------------------------------- */
.Lhllc:
	vmovsd	S_SL(%rsp), %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vcomisd	%xmm1, %xmm0
	jae	.LcopyFL			/* S_L >= 0 */
	vmovsd	S_QS(%rsp), %xmm2
	vcomisd	%xmm1, %xmm2
	jae	.LstarL				/* q* >= 0 */
	vmovsd	S_SR(%rsp), %xmm3
	vcomisd	%xmm1, %xmm3
	jb	.LcopyFR			/* S_R < 0 */
	STARFLUX S_VR, S_UR, S_FR, S_ER, S_SR, S_NRV
	jmp	.Lvisc

.LstarL:
	STARFLUX S_VL, S_UL, S_FL, S_EL, S_SL, S_NLV
	jmp	.Lvisc

.LcopyFL:
	xorl	%r9d, %r9d
4:	vmovsd	S_FL(%rsp,%r9), %xmm0
	vmovsd	%xmm0, (%r12,%r9)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	4b
	jmp	.Lvisc

.LcopyFR:
	xorl	%r9d, %r9d
5:	vmovsd	S_FR(%rsp,%r9), %xmm0
	vmovsd	%xmm0, (%r12,%r9)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	5b
	jmp	.Lvisc

.Lzero:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, 0(%r12)
	vmovsd	%xmm0, 8(%r12)
	vmovsd	%xmm0, 16(%r12)
	vmovsd	%xmm0, 24(%r12)
	vmovsd	%xmm0, 32(%r12)

/* ----------------------- artificial viscosity ------------------------ */
.Lvisc:
	vmovsd	8(%r13), %xmm0			/* u_A */
	vsubsd	8(%rax), %xmm0, %xmm0		/* u_A - u_B */
	vxorpd	%xmm1, %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	S_CV(%rsp), %xmm0, %xmm0	/* nu */
	MKW	%r13, S_WA
	MKW	%rax, S_WB
	xorl	%r9d, %r9d
6:	vmovsd	S_WA(%rsp,%r9), %xmm1
	vsubsd	S_WB(%rsp,%r9), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r12,%r9), %xmm1, %xmm1
	vmovsd	%xmm1, (%r12,%r9)
	addq	$8, %r9
	cmpq	$40, %r9
	jb	6b

/* ------------------- slide plus-state to the next face --------------- */
.Lcopyback:
	vmovsd	S_NEWVL+0(%rsp), %xmm0
	vmovsd	%xmm0, S_VL+0(%rsp)
	vmovsd	S_NEWVL+8(%rsp), %xmm0
	vmovsd	%xmm0, S_VL+8(%rsp)
	vmovsd	S_NEWVL+16(%rsp), %xmm0
	vmovsd	%xmm0, S_VL+16(%rsp)
	vmovsd	S_NEWVL+24(%rsp), %xmm0
	vmovsd	%xmm0, S_VL+24(%rsp)
	vmovsd	S_NEWVL+32(%rsp), %xmm0
	vmovsd	%xmm0, S_VL+32(%rsp)
	vmovsd	S_NEWVL+40(%rsp), %xmm0
	vmovsd	%xmm0, S_VL+40(%rsp)
	vmovsd	S_NEWVL+48(%rsp), %xmm0
	vmovsd	%xmm0, S_VL+48(%rsp)

	incq	%rbx
	cmpq	%rdi, %rbx
	jle	.Lcell

	addq	$FRAME, %rsp
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	ni_faceflux, .-ni_faceflux

/* ---------------------------- constants ------------------------------ */
	.section	.rodata
	.align	16
.LABS:	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.LONE:	.quad	0x3ff0000000000000	/* 1.0      */
.LHALF:	.quad	0x3fe0000000000000	/* 0.5      */
.LC2:	.quad	0x4000000000000000	/* 2.0      */
.LC3:	.quad	0x4008000000000000	/* 3.0      */
.LC025:	.quad	0x3fd0000000000000	/* 0.25     */
.LC13:	.quad	0x3fd5555555555555	/* 1/3      */
.LC16:	.quad	0x3fc5555555555555	/* 1/6      */
.LC56:	.quad	0x3feaaaaaaaaaaaab	/* 5/6      */
.LC76:	.quad	0x3ff2aaaaaaaaaaab	/* 7/6      */
.LC116:	.quad	0x3ffd555555555555	/* 11/6     */
.LC1312:.quad	0x3ff1555555555555	/* 13/12    */
.LC01:	.quad	0x3fb999999999999a	/* 0.1      */
.LC06:	.quad	0x3fe3333333333333	/* 0.6      */
.LC03:	.quad	0x3fd3333333333333	/* 0.3      */
.LC085:	.quad	0x3feb333333333333	/* 0.85     */
.LC075:	.quad	0x3fe8000000000000	/* 0.75     */
.LD1:	.quad	0x3fb9999999999998	/* 0.85-0.75 in double */
.LCEPS:	.double	1e-36
.LETA:	.double	1e-99
	.section	.note.GNU-stack,"",@progbits
