/* ni_faceflux: WENO-Z reconstruction + HLLC/HLL Riemann solver + artificial viscosity
 *
 * void ni_faceflux(long n, const double *q, const long *shock, long hybrid,
 *                  double tiny, double smalldens, double smallpres, double cvisc,
 *                  double *flux)
 *
 * rdi = n, rsi = q, rdx = shock, rcx = hybrid,
 * xmm0 = tiny, xmm1 = smalldens, xmm2 = smallpres, xmm3 = cvisc, r8 = flux
 */

	.text

/* ------------------------------------------------------------------ */
/* stack frame layout (offsets from %rbp, rbp = rsp after the pushes)  */
/* ------------------------------------------------------------------ */
	.set	PPB,     -64		/* Q+ of previous cell  (7 doubles) */
	.set	QPB,    -128		/* Q+ of current cell   (7 doubles) */
	.set	QMB,    -192		/* Q- of current cell   (7 doubles) */
	.set	FLa,    -256		/* F_L  (5) */
	.set	FRa,    -320		/* F_R  (5) */
	.set	ULa,    -384		/* U_L  (5) */
	.set	URa,    -448		/* U_R  (5) */
	.set	USa,    -512		/* U*   (5) */
	.set	RESa,   -576		/* Riemann flux (5) */
	.set	WAa,    -640		/* viscosity state A (5) */
	.set	WBa,    -704		/* viscosity state B (5) */
	.set	S_TINY, -712
	.set	S_SDENS,-720
	.set	S_SPRES,-728
	.set	S_CVISC,-736
	.set	S_HYB,  -744
	.set	S_FC,   -752
	.set	S_SL,   -760
	.set	S_SR,   -768
	.set	S_QST,  -776
	.set	S_PST,  -784
	.set	S_D1,   -792		/* 0.85 - 0.75 (as a double subtraction) */

/* ------------------------------------------------------------------ */
/* macro: build conservative state U and physical flux F from a state */
/*        stored as 7 doubles at \SB(%rbp)                            */
/* ------------------------------------------------------------------ */
.macro	MKSTATE SB, Fa, Ua
	vmovsd	\SB+0(%rbp), %xmm0		/* rho */
	vmovsd	\SB+8(%rbp), %xmm1		/* u   */
	vmovsd	\SB+16(%rbp), %xmm2		/* v   */
	vmovsd	\SB+24(%rbp), %xmm3		/* w   */
	vmovsd	\SB+32(%rbp), %xmm4		/* p   */
	vmulsd	%xmm1, %xmm1, %xmm5
	vmulsd	%xmm2, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm3, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5		/* |u|^2 */
	vmulsd	Khalf(%rip), %xmm0, %xmm6
	vmulsd	%xmm5, %xmm6, %xmm6
	vaddsd	\SB+48(%rbp), %xmm6, %xmm6	/* E */
	vmovsd	%xmm0, \Ua+0(%rbp)
	vmulsd	%xmm1, %xmm0, %xmm7		/* rho*u */
	vmovsd	%xmm7, \Ua+8(%rbp)
	vmulsd	%xmm2, %xmm0, %xmm8
	vmovsd	%xmm8, \Ua+16(%rbp)
	vmulsd	%xmm3, %xmm0, %xmm8
	vmovsd	%xmm8, \Ua+24(%rbp)
	vmovsd	%xmm6, \Ua+32(%rbp)
	vmovsd	%xmm7, \Fa+0(%rbp)
	vmulsd	%xmm1, %xmm7, %xmm8
	vaddsd	%xmm4, %xmm8, %xmm8
	vmovsd	%xmm8, \Fa+8(%rbp)
	vmulsd	%xmm2, %xmm7, %xmm8
	vmovsd	%xmm8, \Fa+16(%rbp)
	vmulsd	%xmm3, %xmm7, %xmm8
	vmovsd	%xmm8, \Fa+24(%rbp)
	vaddsd	%xmm4, %xmm6, %xmm8
	vmulsd	%xmm1, %xmm8, %xmm8
	vmovsd	%xmm8, \Fa+32(%rbp)
.endm

/* ------------------------------------------------------------------ */
/* macro: viscosity state from an unreconstructed cell at (\REG)      */
/* ------------------------------------------------------------------ */
.macro	MKW REG, Wa
	vmovsd	0(\REG), %xmm0
	vmovsd	8(\REG), %xmm1
	vmovsd	16(\REG), %xmm2
	vmovsd	24(\REG), %xmm3
	vmulsd	%xmm1, %xmm1, %xmm5
	vmulsd	%xmm2, %xmm2, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	%xmm3, %xmm3, %xmm6
	vaddsd	%xmm6, %xmm5, %xmm5
	vmulsd	Khalf(%rip), %xmm0, %xmm6
	vmulsd	%xmm5, %xmm6, %xmm6
	vaddsd	48(\REG), %xmm6, %xmm6
	vmovsd	%xmm0, \Wa+0(%rbp)
	vmulsd	%xmm1, %xmm0, %xmm7
	vmovsd	%xmm7, \Wa+8(%rbp)
	vmulsd	%xmm2, %xmm0, %xmm7
	vmovsd	%xmm7, \Wa+16(%rbp)
	vmulsd	%xmm3, %xmm0, %xmm7
	vmovsd	%xmm7, \Wa+24(%rbp)
	vmovsd	%xmm6, \Wa+32(%rbp)
.endm

/* ------------------------------------------------------------------ */
/* macro: RES = F + S*(U* - U)   (HLLC star state)                    */
/* ------------------------------------------------------------------ */
.macro	STARFLUX SB, Fa, Ua, Ssym
	vmovsd	\Ssym(%rbp), %xmm12		/* S */
	vsubsd	\SB+8(%rbp), %xmm12, %xmm13	/* N = S - u */
	vmovsd	S_QST(%rbp), %xmm14		/* q* */
	vsubsd	%xmm14, %xmm12, %xmm15		/* D = S - q* */
	vmovsd	\SB+0(%rbp), %xmm0
	vmulsd	%xmm13, %xmm0, %xmm0
	vdivsd	%xmm15, %xmm0, %xmm0		/* rho*N/D */
	vmovsd	%xmm0, USa+0(%rbp)
	vmulsd	%xmm14, %xmm0, %xmm1
	vmovsd	%xmm1, USa+8(%rbp)
	vmovsd	\Ua+16(%rbp), %xmm1		/* rho*v */
	vmulsd	%xmm13, %xmm1, %xmm1
	vdivsd	%xmm15, %xmm1, %xmm1
	vmovsd	%xmm1, USa+16(%rbp)
	vmovsd	\Ua+24(%rbp), %xmm1		/* rho*w */
	vmulsd	%xmm13, %xmm1, %xmm1
	vdivsd	%xmm15, %xmm1, %xmm1
	vmovsd	%xmm1, USa+24(%rbp)
	vmovsd	\Ua+32(%rbp), %xmm1		/* E */
	vmulsd	%xmm13, %xmm1, %xmm1
	vmovsd	S_PST(%rbp), %xmm2
	vmulsd	%xmm14, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	\SB+32(%rbp), %xmm2
	vmulsd	\SB+8(%rbp), %xmm2, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vdivsd	%xmm15, %xmm1, %xmm1
	vmovsd	%xmm1, USa+32(%rbp)
	xor	%eax, %eax
1:	vmovsd	USa(%rbp,%rax,8), %xmm0
	vsubsd	\Ua(%rbp,%rax,8), %xmm0, %xmm0
	vmulsd	%xmm12, %xmm0, %xmm0
	vaddsd	\Fa(%rbp,%rax,8), %xmm0, %xmm0
	vmovsd	%xmm0, RESa(%rbp,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jb	1b
.endm

/* ------------------------------------------------------------------ */
/* macro: RES = array                                                 */
/* ------------------------------------------------------------------ */
.macro	COPY5 Sa
	xor	%eax, %eax
1:	vmovsd	\Sa(%rbp,%rax,8), %xmm0
	vmovsd	%xmm0, RESa(%rbp,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jb	1b
.endm

/* ================================================================== */
	.globl	ni_faceflux
	.type	ni_faceflux,@function
	.align	16
ni_faceflux:
	push	%rbp
	push	%rbx
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	mov	%rsp, %rbp
	sub	$904, %rsp

	vmovsd	%xmm0, S_TINY(%rbp)
	vmovsd	%xmm1, S_SDENS(%rbp)
	vmovsd	%xmm2, S_SPRES(%rbp)
	vmovsd	%xmm3, S_CVISC(%rbp)
	mov	%rcx, S_HYB(%rbp)

	vmovsd	K085(%rip), %xmm4
	vsubsd	K075(%rip), %xmm4, %xmm4
	vmovsd	%xmm4, S_D1(%rbp)

	mov	%rdi, %r15			/* n */
	lea	112(%rsi), %r12			/* &q[7*(C+3)] for C = -1 */
	mov	%rdx, %r13			/* &shock[C+1] for C = -1 */
	mov	%r8, %r14			/* flux */
	mov	$-1, %rbx			/* C = -1 */

/* ================================================================== */
/* loop over cells C = -1 .. n                                        */
/* ================================================================== */
.Lcell:
/* ---------------- flattening coefficient f_C ---------------------- */
	vmovsd	88(%r12), %xmm0			/* p_{C+1} */
	vsubsd	-24(%r12), %xmm0, %xmm0		/* - p_{C-1} */
	vandpd	Kabs(%rip), %xmm0, %xmm0	/* dp */
	vmovsd	144(%r12), %xmm1		/* p_{C+2} */
	vsubsd	-80(%r12), %xmm1, %xmm1		/* - p_{C-2} */
	vandpd	Kabs(%rip), %xmm1, %xmm1
	vmaxsd	Keta(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* b */
	vmovsd	40(%r12), %xmm3			/* gamma */
	vmulsd	32(%r12), %xmm3, %xmm3		/* gamma*p */
	vdivsd	%xmm3, %xmm0, %xmm3		/* Z */
	vmovsd	K085(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vdivsd	S_D1(%rbp), %xmm4, %xmm4
	vminsd	Kone(%rip), %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4		/* a */
	vmovsd	Kone(%rip), %xmm6		/* f = 1 */
	vmovsd	64(%r12), %xmm7			/* u_{C+1} */
	vucomisd 8(%r12), %xmm7			/* vs u_C */
	jp	.Lflatdone
	jae	.Lflatdone
	vmovsd	K075(%rip), %xmm6
	vsubsd	%xmm3, %xmm6, %xmm6
	vdivsd	Khalf(%rip), %xmm6, %xmm6	/* /(0.75-0.25) */
	vminsd	Kone(%rip), %xmm6, %xmm6
	vmaxsd	%xmm4, %xmm6, %xmm6
.Lflatdone:
	vmovsd	%xmm6, S_FC(%rbp)

/* ---------------- WENO-Z reconstruction, 7 variables -------------- */
	xor	%r9, %r9
.Lvar:
	lea	(%r12,%r9), %rax
	vmovsd	-112(%rax), %xmm0		/* q_{-2} */
	vmovsd	-56(%rax), %xmm1		/* q_{-1} */
	vmovsd	0(%rax), %xmm2			/* q_0   */
	vmovsd	56(%rax), %xmm3			/* q_{+1} */
	vmovsd	112(%rax), %xmm4		/* q_{+2} */

	/* P1 */
	vmulsd	Kthird(%rip), %xmm0, %xmm5
	vmulsd	K76(%rip), %xmm1, %xmm14
	vsubsd	%xmm14, %xmm5, %xmm5
	vmulsd	K116(%rip), %xmm2, %xmm14
	vaddsd	%xmm14, %xmm5, %xmm5
	/* P2 */
	vmulsd	K56(%rip), %xmm2, %xmm6
	vmulsd	K16(%rip), %xmm1, %xmm14
	vsubsd	%xmm14, %xmm6, %xmm6
	vmulsd	Kthird(%rip), %xmm3, %xmm14
	vaddsd	%xmm14, %xmm6, %xmm6
	/* P3 */
	vmulsd	Kthird(%rip), %xmm2, %xmm7
	vmulsd	K56(%rip), %xmm3, %xmm14
	vaddsd	%xmm14, %xmm7, %xmm7
	vmulsd	K16(%rip), %xmm4, %xmm14
	vsubsd	%xmm14, %xmm7, %xmm7
	/* M1 */
	vmulsd	K56(%rip), %xmm1, %xmm8
	vmulsd	K16(%rip), %xmm0, %xmm14
	vsubsd	%xmm14, %xmm8, %xmm8
	vmulsd	Kthird(%rip), %xmm2, %xmm14
	vaddsd	%xmm14, %xmm8, %xmm8
	/* M2 */
	vmulsd	Kthird(%rip), %xmm1, %xmm9
	vmulsd	K56(%rip), %xmm2, %xmm14
	vaddsd	%xmm14, %xmm9, %xmm9
	vmulsd	K16(%rip), %xmm3, %xmm14
	vsubsd	%xmm14, %xmm9, %xmm9
	/* M3 */
	vmulsd	K116(%rip), %xmm2, %xmm10
	vmulsd	K76(%rip), %xmm3, %xmm14
	vsubsd	%xmm14, %xmm10, %xmm10
	vmulsd	Kthird(%rip), %xmm4, %xmm14
	vaddsd	%xmm14, %xmm10, %xmm10

	/* beta1 */
	vaddsd	%xmm1, %xmm1, %xmm14
	vsubsd	%xmm14, %xmm0, %xmm11
	vaddsd	%xmm2, %xmm11, %xmm11
	vmulsd	%xmm11, %xmm11, %xmm11
	vmulsd	K1312(%rip), %xmm11, %xmm11
	vmulsd	K4(%rip), %xmm1, %xmm14
	vsubsd	%xmm14, %xmm0, %xmm15
	vmulsd	K3(%rip), %xmm2, %xmm14
	vaddsd	%xmm14, %xmm15, %xmm15
	vmulsd	%xmm15, %xmm15, %xmm15
	vmulsd	Kqtr(%rip), %xmm15, %xmm15
	vaddsd	%xmm15, %xmm11, %xmm11
	/* beta2 */
	vaddsd	%xmm2, %xmm2, %xmm14
	vsubsd	%xmm14, %xmm1, %xmm12
	vaddsd	%xmm3, %xmm12, %xmm12
	vmulsd	%xmm12, %xmm12, %xmm12
	vmulsd	K1312(%rip), %xmm12, %xmm12
	vsubsd	%xmm3, %xmm1, %xmm15
	vmulsd	%xmm15, %xmm15, %xmm15
	vmulsd	Kqtr(%rip), %xmm15, %xmm15
	vaddsd	%xmm15, %xmm12, %xmm12
	/* beta3 */
	vaddsd	%xmm3, %xmm3, %xmm14
	vsubsd	%xmm14, %xmm2, %xmm13
	vaddsd	%xmm4, %xmm13, %xmm13
	vmulsd	%xmm13, %xmm13, %xmm13
	vmulsd	K1312(%rip), %xmm13, %xmm13
	vmulsd	K3(%rip), %xmm2, %xmm15
	vmulsd	K4(%rip), %xmm3, %xmm14
	vsubsd	%xmm14, %xmm15, %xmm15
	vaddsd	%xmm4, %xmm15, %xmm15
	vmulsd	%xmm15, %xmm15, %xmm15
	vmulsd	Kqtr(%rip), %xmm15, %xmm15
	vaddsd	%xmm15, %xmm13, %xmm13

	/* tau5 = |beta1 - beta3| */
	vsubsd	%xmm13, %xmm11, %xmm14
	vandpd	Kabs(%rip), %xmm14, %xmm14
	/* t_k = 1 + tau5/(beta_k + 1e-36) */
	vaddsd	Keps36(%rip), %xmm11, %xmm11
	vdivsd	%xmm11, %xmm14, %xmm11
	vaddsd	Kone(%rip), %xmm11, %xmm11
	vaddsd	Keps36(%rip), %xmm12, %xmm12
	vdivsd	%xmm12, %xmm14, %xmm12
	vaddsd	Kone(%rip), %xmm12, %xmm12
	vaddsd	Keps36(%rip), %xmm13, %xmm13
	vdivsd	%xmm13, %xmm14, %xmm13
	vaddsd	Kone(%rip), %xmm13, %xmm13

	/* plus side */
	vmulsd	K01(%rip), %xmm11, %xmm0	/* a1+ */
	vmulsd	K06(%rip), %xmm12, %xmm1	/* a2  */
	vmulsd	K03(%rip), %xmm13, %xmm3	/* a3+ */
	vaddsd	%xmm1, %xmm0, %xmm14
	vaddsd	%xmm3, %xmm14, %xmm14
	vmulsd	%xmm5, %xmm0, %xmm15
	vmulsd	%xmm6, %xmm1, %xmm4
	vaddsd	%xmm4, %xmm15, %xmm15
	vmulsd	%xmm7, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm15, %xmm15
	vdivsd	%xmm14, %xmm15, %xmm5		/* WENO+ */
	/* minus side */
	vmulsd	K03(%rip), %xmm11, %xmm0	/* a1- */
	vmulsd	K01(%rip), %xmm13, %xmm3	/* a3- */
	vaddsd	%xmm1, %xmm0, %xmm14
	vaddsd	%xmm3, %xmm14, %xmm14
	vmulsd	%xmm8, %xmm0, %xmm15
	vmulsd	%xmm9, %xmm1, %xmm4
	vaddsd	%xmm4, %xmm15, %xmm15
	vmulsd	%xmm10, %xmm3, %xmm4
	vaddsd	%xmm4, %xmm15, %xmm15
	vdivsd	%xmm14, %xmm15, %xmm6		/* WENO- */

	/* flattening blend */
	vmovsd	S_FC(%rbp), %xmm7
	vmovsd	Kone(%rip), %xmm14
	vsubsd	%xmm7, %xmm14, %xmm14		/* 1-f */
	vmulsd	%xmm2, %xmm14, %xmm15		/* (1-f)*q0 */
	vmulsd	%xmm7, %xmm5, %xmm5
	vaddsd	%xmm15, %xmm5, %xmm5		/* q+ */
	vmulsd	%xmm7, %xmm6, %xmm6
	vaddsd	%xmm15, %xmm6, %xmm6		/* q- */

	/* monotonicity */
	vsubsd	%xmm2, %xmm5, %xmm0
	vsubsd	%xmm6, %xmm2, %xmm1
	vmulsd	%xmm1, %xmm0, %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vucomisd %xmm1, %xmm0
	jp	.Lkeep
	ja	.Lkeep
	vmovapd	%xmm2, %xmm5
	vmovapd	%xmm2, %xmm6
.Lkeep:
	vmovsd	%xmm5, QPB(%rbp,%r9,1)
	vmovsd	%xmm6, QMB(%rbp,%r9,1)
	add	$8, %r9
	cmp	$56, %r9
	jne	.Lvar

/* ---------------- face computation (only for C >= 0) -------------- */
	test	%rbx, %rbx
	js	.Lnoface

	/* clamp density / pressure */
	vmovsd	PPB+0(%rbp), %xmm0
	vmaxsd	S_SDENS(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, PPB+0(%rbp)
	vmovsd	PPB+32(%rbp), %xmm0
	vmaxsd	S_SPRES(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, PPB+32(%rbp)
	vmovsd	QMB+0(%rbp), %xmm0
	vmaxsd	S_SDENS(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, QMB+0(%rbp)
	vmovsd	QMB+32(%rbp), %xmm0
	vmaxsd	S_SPRES(%rbp), %xmm0, %xmm0
	vmovsd	%xmm0, QMB+32(%rbp)

	/* tiny test */
	vmovsd	S_TINY(%rbp), %xmm15
	vmovsd	PPB+0(%rbp), %xmm0
	vucomisd %xmm15, %xmm0
	jb	.Lzeroflux
	vmovsd	PPB+32(%rbp), %xmm0
	vucomisd %xmm15, %xmm0
	jb	.Lzeroflux
	vmovsd	QMB+0(%rbp), %xmm0
	vucomisd %xmm15, %xmm0
	jb	.Lzeroflux
	vmovsd	QMB+32(%rbp), %xmm0
	vucomisd %xmm15, %xmm0
	jb	.Lzeroflux

	MKSTATE PPB, FLa, ULa
	MKSTATE QMB, FRa, URa

	/* sound speeds and signal speeds */
	vmovsd	PPB+40(%rbp), %xmm0
	vmulsd	PPB+32(%rbp), %xmm0, %xmm0
	vdivsd	PPB+0(%rbp), %xmm0, %xmm0
	vsqrtsd	%xmm0, %xmm0, %xmm10		/* cL */
	vmovsd	QMB+40(%rbp), %xmm1
	vmulsd	QMB+32(%rbp), %xmm1, %xmm1
	vdivsd	QMB+0(%rbp), %xmm1, %xmm1
	vsqrtsd	%xmm1, %xmm1, %xmm11		/* cR */
	vmovsd	PPB+8(%rbp), %xmm2
	vmovsd	QMB+8(%rbp), %xmm3
	vsubsd	%xmm10, %xmm2, %xmm4
	vsubsd	%xmm11, %xmm3, %xmm5
	vminsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, S_SL(%rbp)
	vaddsd	%xmm10, %xmm2, %xmm4
	vaddsd	%xmm11, %xmm3, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, S_SR(%rbp)

	cmpq	$0, S_HYB(%rbp)
	je	.Lhllc
	mov	-8(%r13), %rax
	orq	0(%r13), %rax
	jz	.Lhllc

/* ---------------- hybrid HLL ---------------- */
	vmovsd	S_SL(%rbp), %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vucomisd %xmm1, %xmm0
	ja	.LuseFL
	vmovsd	S_SR(%rbp), %xmm0
	vucomisd %xmm1, %xmm0
	jb	.LuseFR
	vmovsd	S_SR(%rbp), %xmm12
	vmovsd	S_SL(%rbp), %xmm13
	vsubsd	%xmm13, %xmm12, %xmm14		/* SR - SL */
	vmulsd	%xmm13, %xmm12, %xmm15		/* SR*SL   */
	xor	%eax, %eax
.Lhllloop:
	vmovsd	FLa(%rbp,%rax,8), %xmm0
	vmulsd	%xmm12, %xmm0, %xmm0
	vmovsd	FRa(%rbp,%rax,8), %xmm1
	vmulsd	%xmm13, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	URa(%rbp,%rax,8), %xmm1
	vsubsd	ULa(%rbp,%rax,8), %xmm1, %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vdivsd	%xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, RESa(%rbp,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jb	.Lhllloop
	jmp	.Lvisc

/* ---------------- HLLC ---------------- */
.Lhllc:
	vmovsd	S_SL(%rbp), %xmm0
	vxorpd	%xmm1, %xmm1, %xmm1
	vucomisd %xmm1, %xmm0
	jae	.LuseFL
	vmovsd	S_SL(%rbp), %xmm12
	vsubsd	PPB+8(%rbp), %xmm12, %xmm13	/* NL */
	vmovsd	S_SR(%rbp), %xmm14
	vsubsd	QMB+8(%rbp), %xmm14, %xmm15	/* NR */
	vmovsd	URa+8(%rbp), %xmm0		/* rhoR*uR */
	vmulsd	%xmm15, %xmm0, %xmm0
	vmovsd	ULa+8(%rbp), %xmm1		/* rhoL*uL */
	vmulsd	%xmm13, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vaddsd	PPB+32(%rbp), %xmm0, %xmm0
	vsubsd	QMB+32(%rbp), %xmm0, %xmm0
	vmovsd	QMB+0(%rbp), %xmm1
	vmulsd	%xmm15, %xmm1, %xmm1
	vmovsd	PPB+0(%rbp), %xmm2
	vmulsd	%xmm13, %xmm2, %xmm2		/* rhoL*NL */
	vsubsd	%xmm2, %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm0		/* q* */
	vmovsd	%xmm0, S_QST(%rbp)
	vsubsd	PPB+8(%rbp), %xmm0, %xmm3
	vmulsd	%xmm3, %xmm2, %xmm3
	vaddsd	PPB+32(%rbp), %xmm3, %xmm3	/* p* */
	vmovsd	%xmm3, S_PST(%rbp)
	vxorpd	%xmm1, %xmm1, %xmm1
	vucomisd %xmm1, %xmm0
	jae	.Lstarl
	vmovsd	S_SR(%rbp), %xmm0
	vucomisd %xmm1, %xmm0
	jae	.Lstarr
	jmp	.LuseFR
.Lstarl:
	STARFLUX PPB, FLa, ULa, S_SL
	jmp	.Lvisc
.Lstarr:
	STARFLUX QMB, FRa, URa, S_SR
	jmp	.Lvisc

.LuseFL:
	COPY5	FLa
	jmp	.Lvisc
.LuseFR:
	COPY5	FRa
	jmp	.Lvisc

.Lzeroflux:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, RESa+0(%rbp)
	vmovsd	%xmm0, RESa+8(%rbp)
	vmovsd	%xmm0, RESa+16(%rbp)
	vmovsd	%xmm0, RESa+24(%rbp)
	vmovsd	%xmm0, RESa+32(%rbp)

/* ---------------- artificial viscosity and store ---------------- */
.Lvisc:
	lea	-56(%r12), %rcx
	MKW	%rcx, WAa
	MKW	%r12, WBa
	vmovsd	-48(%r12), %xmm0		/* u_A */
	vsubsd	8(%r12), %xmm0, %xmm0		/* u_A - u_B */
	vxorpd	%xmm1, %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	S_CVISC(%rbp), %xmm0, %xmm0	/* nu */
	xor	%eax, %eax
.Lvloop:
	vmovsd	WAa(%rbp,%rax,8), %xmm2
	vsubsd	WBa(%rbp,%rax,8), %xmm2, %xmm2
	vmulsd	%xmm0, %xmm2, %xmm2
	vaddsd	RESa(%rbp,%rax,8), %xmm2, %xmm2
	vmovsd	%xmm2, (%r14,%rax,8)
	inc	%rax
	cmp	$5, %rax
	jb	.Lvloop
	add	$40, %r14

.Lnoface:
	/* PP <- QP (7 doubles) */
	vmovupd	QPB+0(%rbp), %xmm0
	vmovupd	%xmm0, PPB+0(%rbp)
	vmovupd	QPB+16(%rbp), %xmm0
	vmovupd	%xmm0, PPB+16(%rbp)
	vmovupd	QPB+32(%rbp), %xmm0
	vmovupd	%xmm0, PPB+32(%rbp)
	vmovsd	QPB+48(%rbp), %xmm0
	vmovsd	%xmm0, PPB+48(%rbp)

	add	$56, %r12
	add	$8, %r13
	inc	%rbx
	cmp	%r15, %rbx
	jle	.Lcell

	mov	%rbp, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret
	.size	ni_faceflux, .-ni_faceflux

/* ================================================================== */
	.section .rodata
	.align	16
Kabs:	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
Kthird:	.quad	0x3fd5555555555555		/* 1/3   */
K76:	.quad	0x3ff2aaaaaaaaaaab		/* 7/6   */
K116:	.quad	0x3ffd555555555555		/* 11/6  */
K16:	.quad	0x3fc5555555555555		/* 1/6   */
K56:	.quad	0x3feaaaaaaaaaaaab		/* 5/6   */
K1312:	.quad	0x3ff1555555555555		/* 13/12 */
Kqtr:	.quad	0x3fd0000000000000		/* 1/4   */
Khalf:	.quad	0x3fe0000000000000		/* 1/2   */
Kone:	.quad	0x3ff0000000000000		/* 1.0   */
K3:	.quad	0x4008000000000000		/* 3.0   */
K4:	.quad	0x4010000000000000		/* 4.0   */
K01:	.quad	0x3fb999999999999a		/* 0.1   */
K06:	.quad	0x3fe3333333333333		/* 0.6   */
K03:	.quad	0x3fd3333333333333		/* 0.3   */
K085:	.quad	0x3feb333333333333		/* 0.85  */
K075:	.quad	0x3fe8000000000000		/* 0.75  */
Keps36:	.double	1.0e-36
Keta:	.double	1.0e-99

	.section .note.GNU-stack,"",@progbits
