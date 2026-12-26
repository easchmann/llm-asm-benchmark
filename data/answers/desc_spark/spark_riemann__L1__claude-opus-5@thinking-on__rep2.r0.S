/* spark_riemann: HLLC / HLLE Riemann solver sweep, x86-64 System V
 *
 *   void spark_riemann(long n, const double *qm, const double *qp,
 *                      const long *shock, long hybrid, double tiny,
 *                      double *flux);
 *
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 */

	.text

/* ------------------------------------------------------------------ *
 * MKSTATE p, Ub, Fb
 *   p  : register holding pointer to the 7 doubles of one side
 *   Ub : stack offset of the 5 conserved variables U
 *   Fb : stack offset of the 5 physical fluxes F
 * ------------------------------------------------------------------ */
.macro MKSTATE p, Ub, Fb
	movsd	8(\p), %xmm0		/* u            */
	mulsd	%xmm0, %xmm0		/* u*u          */
	movsd	16(\p), %xmm1		/* v            */
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0		/* u*u+v*v      */
	movsd	24(\p), %xmm1		/* w            */
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0		/* u*u+v*v+w*w  */
	movsd	0(\p), %xmm1		/* rho          */
	movsd	.Lhalf(%rip), %xmm2
	mulsd	%xmm1, %xmm2		/* 0.5*rho      */
	mulsd	%xmm0, %xmm2
	addsd	48(\p), %xmm2		/* E = 0.5*rho*q2 + re */
	movsd	%xmm1, \Ub+0(%rsp)	/* U0 = rho     */
	movsd	%xmm2, \Ub+32(%rsp)	/* U4 = E       */
	movsd	8(\p), %xmm3		/* u            */
	movsd	%xmm1, %xmm4
	mulsd	%xmm3, %xmm4		/* rho*u        */
	movsd	%xmm4, \Ub+8(%rsp)	/* U1           */
	movsd	%xmm4, \Fb+0(%rsp)	/* F0 = rho*u   */
	movsd	%xmm1, %xmm5
	mulsd	16(\p), %xmm5		/* rho*v        */
	movsd	%xmm5, \Ub+16(%rsp)	/* U2           */
	movsd	%xmm1, %xmm6
	mulsd	24(\p), %xmm6		/* rho*w        */
	movsd	%xmm6, \Ub+24(%rsp)	/* U3           */
	movsd	%xmm4, %xmm7
	mulsd	%xmm3, %xmm7
	addsd	32(\p), %xmm7		/* rho*u*u + p  */
	movsd	%xmm7, \Fb+8(%rsp)	/* F1           */
	movsd	%xmm4, %xmm7
	mulsd	16(\p), %xmm7		/* rho*u*v      */
	movsd	%xmm7, \Fb+16(%rsp)	/* F2           */
	movsd	%xmm4, %xmm7
	mulsd	24(\p), %xmm7		/* rho*u*w      */
	movsd	%xmm7, \Fb+24(%rsp)	/* F3           */
	movsd	%xmm2, %xmm7
	addsd	32(\p), %xmm7
	mulsd	%xmm3, %xmm7		/* (E+p)*u      */
	movsd	%xmm7, \Fb+32(%rsp)	/* F4           */
.endm

/* ------------------------------------------------------------------ *
 * HLLEC k : one component of the HLLE average flux
 *   xmm0 = SL, xmm2 = SR, xmm3 = SR*SL, xmm4 = SR-SL
 * ------------------------------------------------------------------ */
.macro HLLEC k
	movsd	128+\k(%rsp), %xmm5	/* F_L            */
	mulsd	%xmm2, %xmm5		/* SR*F_L         */
	movsd	168+\k(%rsp), %xmm6	/* F_R            */
	mulsd	%xmm0, %xmm6		/* SL*F_R         */
	subsd	%xmm6, %xmm5
	movsd	88+\k(%rsp), %xmm6	/* U_R            */
	subsd	48+\k(%rsp), %xmm6	/* U_R - U_L      */
	mulsd	%xmm3, %xmm6		/* SR*SL*(dU)     */
	addsd	%xmm6, %xmm5
	divsd	%xmm4, %xmm5		/* /(SR-SL)       */
	movsd	%xmm5, \k(%r9)
.endm

/* ------------------------------------------------------------------ *
 * stack frame (208 bytes)
 *     0  tiny
 *     8  SL
 *    16  SR
 *    24  qs
 *    32  ps
 *    40  (pad)
 *    48  U_L[5]   (48,56,64,72,80)
 *    88  U_R[5]   (88,96,104,112,120)
 *   128  F_L[5]   (128,136,144,152,160)
 *   168  F_R[5]   (168,176,184,192,200)
 * ------------------------------------------------------------------ */

	.globl	spark_riemann
	.type	spark_riemann, @function
spark_riemann:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$208, %rsp

	movsd	%xmm0, 0(%rsp)		/* tiny */
	addq	$56, %rsi		/* R state ptr = qm + 7*(f+1) */
	incq	%rdi			/* n+1 faces */

.Lloop:
	/* ---- degenerate state test: 0 < x < tiny for rho_L,p_L,rho_R,p_R */
	xorpd	%xmm0, %xmm0
	movsd	0(%rdx), %xmm1		/* rho_L */
	comisd	%xmm0, %xmm1
	jbe	1f
	comisd	0(%rsp), %xmm1
	jb	.Lzero
1:
	movsd	32(%rdx), %xmm1		/* p_L */
	comisd	%xmm0, %xmm1
	jbe	1f
	comisd	0(%rsp), %xmm1
	jb	.Lzero
1:
	movsd	0(%rsi), %xmm1		/* rho_R */
	comisd	%xmm0, %xmm1
	jbe	1f
	comisd	0(%rsp), %xmm1
	jb	.Lzero
1:
	movsd	32(%rsi), %xmm1		/* p_R */
	comisd	%xmm0, %xmm1
	jbe	1f
	comisd	0(%rsp), %xmm1
	jb	.Lzero
1:
	/* ---- sound speeds --------------------------------------------- */
	movsd	40(%rdx), %xmm1		/* gamma_L */
	mulsd	32(%rdx), %xmm1
	divsd	0(%rdx), %xmm1
	sqrtsd	%xmm1, %xmm1		/* c_L */
	movsd	40(%rsi), %xmm2		/* gamma_R */
	mulsd	32(%rsi), %xmm2
	divsd	0(%rsi), %xmm2
	sqrtsd	%xmm2, %xmm2		/* c_R */

	/* ---- signal speeds -------------------------------------------- */
	movsd	8(%rdx), %xmm3		/* u_L */
	movsd	8(%rsi), %xmm4		/* u_R */
	movsd	%xmm3, %xmm5
	subsd	%xmm1, %xmm5		/* u_L - c_L */
	movsd	%xmm4, %xmm6
	subsd	%xmm2, %xmm6		/* u_R - c_R */
	minsd	%xmm6, %xmm5
	movsd	%xmm5, 8(%rsp)		/* SL */
	addsd	%xmm1, %xmm3		/* u_L + c_L */
	addsd	%xmm2, %xmm4		/* u_R + c_R */
	maxsd	%xmm4, %xmm3
	movsd	%xmm3, 16(%rsp)		/* SR */

	/* ---- conserved states and physical fluxes --------------------- */
	MKSTATE	%rdx, 48, 128
	MKSTATE	%rsi, 88, 168

	/* ---- solver selection ----------------------------------------- */
	testq	%r8, %r8
	je	.Lhllc
	movq	0(%rcx), %r10		/* shock[f]   (cell f-1) */
	orq	8(%rcx), %r10		/* shock[f+1] (cell f)   */
	jnz	.Lhlle

/* ======================= HLLC ======================================= */
.Lhllc:
	movsd	8(%rsp), %xmm0		/* SL */
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	jae	.LcopyFL		/* SL >= 0 */

	/* qs */
	movsd	16(%rsp), %xmm2
	subsd	8(%rsi), %xmm2		/* mR = SR - u_R */
	movsd	8(%rsp), %xmm3
	subsd	8(%rdx), %xmm3		/* mL = SL - u_L */
	movsd	96(%rsp), %xmm4		/* rho_R*u_R */
	mulsd	%xmm2, %xmm4
	movsd	56(%rsp), %xmm5		/* rho_L*u_L */
	mulsd	%xmm3, %xmm5
	subsd	%xmm5, %xmm4
	addsd	32(%rdx), %xmm4		/* + p_L */
	subsd	32(%rsi), %xmm4		/* - p_R */
	movsd	88(%rsp), %xmm5		/* rho_R */
	mulsd	%xmm2, %xmm5
	movsd	48(%rsp), %xmm6		/* rho_L */
	mulsd	%xmm3, %xmm6		/* rho_L*mL */
	subsd	%xmm6, %xmm5		/* denominator */
	divsd	%xmm5, %xmm4		/* qs */
	movsd	%xmm4, 24(%rsp)

	/* ps = rho_L*(SL-u_L)*(qs-u_L) + p_L */
	movsd	%xmm4, %xmm7
	subsd	8(%rdx), %xmm7
	mulsd	%xmm6, %xmm7
	addsd	32(%rdx), %xmm7
	movsd	%xmm7, 32(%rsp)		/* ps */

	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm4		/* qs vs 0 */
	jae	.LsideL
	movsd	16(%rsp), %xmm0		/* SR */
	comisd	%xmm1, %xmm0
	jae	.LsideR
	jmp	.LcopyFR

.LsideL:
	movq	%rdx, %r10		/* state ptr */
	leaq	48(%rsp), %r11		/* U base    */
	leaq	128(%rsp), %rax		/* F base    */
	movsd	8(%rsp), %xmm0		/* S = SL    */
	jmp	.Lstar
.LsideR:
	movq	%rsi, %r10
	leaq	88(%rsp), %r11
	leaq	168(%rsp), %rax
	movsd	16(%rsp), %xmm0		/* S = SR    */

.Lstar:
	movsd	%xmm0, %xmm1
	subsd	8(%r10), %xmm1		/* m = S - u_K */
	movsd	%xmm0, %xmm2
	subsd	24(%rsp), %xmm2		/* d = S - qs  */

	/* component 0 */
	movsd	0(%r10), %xmm3		/* rho_K */
	mulsd	%xmm1, %xmm3
	divsd	%xmm2, %xmm3		/* Us0 */
	movsd	%xmm3, %xmm4
	subsd	0(%r11), %xmm4
	mulsd	%xmm0, %xmm4
	addsd	0(%rax), %xmm4
	movsd	%xmm4, 0(%r9)

	/* component 1 */
	movsd	%xmm3, %xmm4
	mulsd	24(%rsp), %xmm4		/* Us1 = Us0*qs */
	subsd	8(%r11), %xmm4
	mulsd	%xmm0, %xmm4
	addsd	8(%rax), %xmm4
	movsd	%xmm4, 8(%r9)

	/* component 2 */
	movsd	16(%r11), %xmm4		/* rho_K*v_K */
	mulsd	%xmm1, %xmm4
	divsd	%xmm2, %xmm4
	subsd	16(%r11), %xmm4
	mulsd	%xmm0, %xmm4
	addsd	16(%rax), %xmm4
	movsd	%xmm4, 16(%r9)

	/* component 3 */
	movsd	24(%r11), %xmm4		/* rho_K*w_K */
	mulsd	%xmm1, %xmm4
	divsd	%xmm2, %xmm4
	subsd	24(%r11), %xmm4
	mulsd	%xmm0, %xmm4
	addsd	24(%rax), %xmm4
	movsd	%xmm4, 24(%r9)

	/* component 4 */
	movsd	32(%r11), %xmm4		/* E_K */
	mulsd	%xmm1, %xmm4
	divsd	%xmm2, %xmm4
	movsd	32(%rsp), %xmm5		/* ps */
	mulsd	24(%rsp), %xmm5		/* ps*qs */
	movsd	32(%r10), %xmm6		/* p_K */
	mulsd	8(%r10), %xmm6		/* p_K*u_K */
	subsd	%xmm6, %xmm5
	divsd	%xmm2, %xmm5
	addsd	%xmm5, %xmm4		/* Us4 */
	subsd	32(%r11), %xmm4
	mulsd	%xmm0, %xmm4
	addsd	32(%rax), %xmm4
	movsd	%xmm4, 32(%r9)
	jmp	.Lnext

/* ======================= HLLE ======================================= */
.Lhlle:
	movsd	8(%rsp), %xmm0		/* SL */
	xorpd	%xmm1, %xmm1
	comisd	%xmm1, %xmm0
	ja	.LcopyFL		/* SL > 0 */
	movsd	16(%rsp), %xmm2		/* SR */
	comisd	%xmm1, %xmm2
	jb	.LcopyFR		/* SR < 0 */
	movsd	%xmm2, %xmm3
	mulsd	%xmm0, %xmm3		/* SR*SL   */
	movsd	%xmm2, %xmm4
	subsd	%xmm0, %xmm4		/* SR-SL   */
	HLLEC	0
	HLLEC	8
	HLLEC	16
	HLLEC	24
	HLLEC	32
	jmp	.Lnext

/* ---------------- flux copies / zero flux --------------------------- */
.LcopyFL:
	movups	128(%rsp), %xmm0
	movups	%xmm0, 0(%r9)
	movups	144(%rsp), %xmm0
	movups	%xmm0, 16(%r9)
	movsd	160(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext

.LcopyFR:
	movups	168(%rsp), %xmm0
	movups	%xmm0, 0(%r9)
	movups	184(%rsp), %xmm0
	movups	%xmm0, 16(%r9)
	movsd	200(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext

.Lzero:
	xorps	%xmm0, %xmm0
	movups	%xmm0, 0(%r9)
	movups	%xmm0, 16(%r9)
	movsd	%xmm0, 32(%r9)

.Lnext:
	addq	$56, %rdx		/* next left state  */
	addq	$56, %rsi		/* next right state */
	addq	$8, %rcx		/* next shock pair  */
	addq	$40, %r9		/* next flux        */
	decq	%rdi
	jnz	.Lloop

	movq	%rbp, %rsp
	popq	%rbp
	ret
	.size	spark_riemann, .-spark_riemann

	.section .rodata
	.align	8
.Lhalf:
	.double	0.5

	.section .note.GNU-stack,"",@progbits
