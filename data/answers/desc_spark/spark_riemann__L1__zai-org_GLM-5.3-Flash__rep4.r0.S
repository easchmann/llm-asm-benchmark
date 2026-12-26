/* ============================================================================
 * spark_riemann — HLLC/HLLE approximate Riemann fluxes
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny, double *flux)
 *
 * System V AMD64 args:
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 *
 * Per face f (0..n):
 *   L state = qp  of cell f-1  -> base rdx = qp + 56*f
 *   R state = qm  of cell f    -> base rsi = qm + 56*(f+1)
 *   shock[f] (cell f-1), shock[f+1] (cell f) -> base rcx = shock + 8*f
 *   flux face f -> base r9 = flux + 40*f
 * ==========================================================================*/

	.section .text
	.p2align 4
	.globl	spark_riemann
	.type	spark_riemann, @function

/* ---- stack frame layout (offsets from %rsp) ---- */
.equ	TOFF,	0			/* tiny                                   */
.equ	SLSP,	8			/* SL                                     */
.equ	SRSP,	16			/* SR                                     */
.equ	FLS,	24			/* F_L[5]  : 24..63                       */
.equ	FRS,	64			/* F_R[5]  : 64..103                      */
.equ	ULS,	104			/* U_L[5]  : 104..143                     */
.equ	URS,	144			/* U_R[5]  : 144..183                     */
.equ	USS,	184			/* U_star[5] : 184..223                   */
.equ	QSS,	224			/* q_star                                 */
.equ	PSS,	232			/* p_star                                 */
.equ	FRAMESZ, 240

/* ------------------------------------------------------------------ */
/* U_K = (rho, rho*u, rho*v, rho*w, E) and                             */
/* F_K = (rho*u, rho*u^2+p, rho*u*v, rho*u*w, (E+p)*u)                 */
/* for the 7-double state at (\b); xmm15 must hold 0.5                  */
/* ------------------------------------------------------------------ */
.macro	STATEK	b, ub, fb
	movsd	(\b), %xmm1			/* rho_K            */
	movsd	%xmm1, \ub(%rsp)
	movsd	8(\b), %xmm2			/* u_K              */
	movsd	%xmm2, %xmm3
	mulsd	%xmm1, %xmm3			/* rho_K*u_K        */
	movsd	%xmm3, \ub+8(%rsp)
	movsd	16(\b), %xmm4			/* v_K              */
	movsd	%xmm1, %xmm5
	mulsd	%xmm4, %xmm5			/* rho_K*v_K        */
	movsd	%xmm5, \ub+16(%rsp)
	movsd	24(\b), %xmm6			/* w_K              */
	movsd	%xmm1, %xmm7
	mulsd	%xmm6, %xmm7			/* rho_K*w_K        */
	movsd	%xmm7, \ub+24(%rsp)
	movsd	%xmm2, %xmm8
	mulsd	%xmm2, %xmm8			/* u^2              */
	movsd	%xmm4, %xmm9
	mulsd	%xmm4, %xmm9			/* v^2              */
	addsd	%xmm9, %xmm8
	movsd	%xmm6, %xmm9
	mulsd	%xmm6, %xmm9			/* w^2              */
	addsd	%xmm9, %xmm8
	mulsd	%xmm1, %xmm8			/* *rho_K           */
	mulsd	%xmm15, %xmm8			/* *0.5             */
	addsd	48(\b), %xmm8			/* + re_K  -> E_K   */
	movsd	%xmm8, \ub+32(%rsp)
	movsd	%xmm3, \fb(%rsp)		/* F[0] = rho*u     */
	movsd	%xmm3, %xmm9
	mulsd	%xmm2, %xmm9			/* rho*u*u          */
	addsd	32(\b), %xmm9			/* + p_K            */
	movsd	%xmm9, \fb+8(%rsp)
	movsd	%xmm3, %xmm9
	mulsd	%xmm4, %xmm9			/* rho*u*v          */
	movsd	%xmm9, \fb+16(%rsp)
	movsd	%xmm3, %xmm9
	mulsd	%xmm6, %xmm9			/* rho*u*w          */
	movsd	%xmm9, \fb+24(%rsp)
	movsd	%xmm8, %xmm9
	addsd	32(\b), %xmm9			/* E + p            */
	mulsd	%xmm2, %xmm9			/* (E+p)*u          */
	movsd	%xmm9, \fb+32(%rsp)
.endm

/* copy five doubles: \so(\sb) -> \do(\db) */
.macro	CP5	sb, so, db, do
	movups	\so(\sb), %xmm0
	movups	%xmm0, \do(\db)
	movups	16+\so(\sb), %xmm0
	movups	%xmm0, 16+\do(\db)
	movsd	32+\so(\sb), %xmm0
	movsd	%xmm0, 32+\do(\db)
.endm

spark_riemann:
	push	%rbp
	mov	%rsp, %rbp
	push	%rbx
	push	%r12
	sub	$FRAMESZ, %rsp

	/* rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux */
	mov	%r8, %rbx				/* hybrid                     */
	lea	1(%rdi), %r12				/* face counter = n+1         */
	movsd	%xmm0, TOFF(%rsp)			/* save tiny                  */
	movabs	$0x3fe0000000000000, %rax
	movq	%rax, %xmm15				/* constant 0.5               */
	add	$56, %rsi				/* rsi: qm state of cell f    */

.face_loop:
	/* ---- zero-flux guard: any of rho_L,rho_R,p_L,p_R in (0,tiny) ---- */
	movsd	TOFF(%rsp), %xmm0
	movsd	(%rdx), %xmm1				/* rho_L */
	movsd	(%rsi), %xmm2				/* rho_R */
	unpcklpd %xmm2, %xmm1				/* (rho_L, rho_R) */
	movsd	32(%rdx), %xmm2				/* p_L   */
	movsd	32(%rsi), %xmm3				/* p_R   */
	unpcklpd %xmm3, %xmm2				/* (p_L, p_R) */
	movsd	%xmm0, %xmm4
	unpcklpd %xmm4, %xmm4				/* (tiny, tiny) */
	xorpd	%xmm5, %xmm5				/* (0, 0) */
	movapd	%xmm5, %xmm6
	cmpltpd	%xmm1, %xmm6				/* 0 < rho */
	movapd	%xmm1, %xmm7
	cmpltpd	%xmm4, %xmm7				/* rho < tiny */
	andpd	%xmm7, %xmm6
	movapd	%xmm5, %xmm8
	cmpltpd	%xmm2, %xmm8				/* 0 < p   */
	movapd	%xmm2, %xmm7
	cmpltpd	%xmm4, %xmm7				/* p < tiny */
	andpd	%xmm7, %xmm8
	orpd	%xmm8, %xmm6
	movmskpd %xmm6, %eax
	test	%eax, %eax
	jnz	.zeroflux

	/* ---- sound speeds: c_K = sqrt(gamma_K * p_K / rho_K) ---- */
	movsd	40(%rdx), %xmm1
	mulsd	32(%rdx), %xmm1
	divsd	(%rdx), %xmm1
	sqrtsd	%xmm1, %xmm1				/* c_L */
	movsd	40(%rsi), %xmm2
	mulsd	32(%rsi), %xmm2
	divsd	(%rsi), %xmm2
	sqrtsd	%xmm2, %xmm2				/* c_R */

	/* ---- SL = min(u_L-c_L, u_R-c_R); SR = max(u_L+c_L, u_R+c_R) ---- */
	movsd	8(%rdx), %xmm3				/* u_L */
	movsd	8(%rsi), %xmm4				/* u_R */
	movsd	%xmm3, %xmm5
	subsd	%xmm1, %xmm5				/* u_L - c_L */
	movsd	%xmm4, %xmm6
	subsd	%xmm2, %xmm6				/* u_R - c_R */
	minsd	%xmm6, %xmm5				/* SL */
	movsd	%xmm5, SLSP(%rsp)
	movsd	%xmm3, %xmm6
	addsd	%xmm1, %xmm6				/* u_L + c_L */
	movsd	%xmm4, %xmm7
	addsd	%xmm2, %xmm7				/* u_R + c_R */
	maxsd	%xmm7, %xmm6				/* SR */
	movsd	%xmm6, SRSP(%rsp)

	/* ---- conserved states U_K and physical fluxes F_K ---- */
	STATEK	%rdx, ULS, FLS
	STATEK	%rsi, URS, FRS

	/* ---- HLLE if hybrid && (shock[f] || shock[f+1]); else HLLC ---- */
	test	%rbx, %rbx
	jz	.do_hllc
	mov	(%rcx), %rax				/* shock[f]   */
	or	8(%rcx), %rax				/* shock[f+1] */
	jz	.do_hllc

.do_hlle:
	movsd	SLSP(%rsp), %xmm5			/* SL */
	movsd	SRSP(%rsp), %xmm6			/* SR */
	xorpd	%xmm7, %xmm7
	comisd	%xmm7, %xmm5
	ja	.copy_FL				/* SL > 0  -> F = F_L */
	comisd	%xmm7, %xmm6
	jb	.copy_FR				/* SR < 0  -> F = F_R */
	/* F = (SR*F_L - SL*F_R + SR*SL*(U_R - U_L)) / (SR - SL) */
	movsd	%xmm6, %xmm8
	subsd	%xmm5, %xmm8				/* SR - SL */
	mulsd	%xmm6, %xmm5				/* SR*SL */
	xor	%eax, %eax
1:	movsd	%xmm6, %xmm9
	mulsd	FLS(%rsp,%rax), %xmm9			/* SR*F_L[v] */
	movsd	SLSP(%rsp), %xmm10
	mulsd	FRS(%rsp,%rax), %xmm10			/* SL*F_R[v] */
	subsd	%xmm10, %xmm9
	movsd	URS(%rsp,%rax), %xmm10
	subsd	ULS(%rsp,%rax), %xmm10			/* U_R[v]-U_L[v] */
	mulsd	%xmm5, %xmm10				/* SR*SL*(U_R-U_L) */
	addsd	%xmm10, %xmm9
	divsd	%xmm8, %xmm9
	movsd	%xmm9, (%r9,%rax)
	add	$8, %rax
	cmp	$40, %rax
	jb	1b
	jmp	.next_face

.do_hllc:
	movsd	SLSP(%rsp), %xmm5			/* SL */
	xorpd	%xmm7, %xmm7
	comisd	%xmm7, %xmm5
	jae	.copy_FL				/* SL >= 0 -> F = F_L */
	movsd	SRSP(%rsp), %xmm6			/* SR */

	/* q_star = (rho_R*u_R*(SR-u_R) - rho_L*u_L*(SL-u_L) + p_L - p_R)
	     / (rho_R*(SR-u_R) - rho_L*(SL-u_L)) */
	movsd	%xmm6, %xmm1
	subsd	8(%rsi), %xmm1				/* SR - u_R */
	movsd	(%rsi), %xmm2				/* rho_R */
	movsd	%xmm2, %xmm3
	mulsd	%xmm1, %xmm3				/* rho_R*(SR-u_R) */
	movsd	%xmm2, %xmm4
	mulsd	8(%rsi), %xmm4				/* rho_R*u_R */
	mulsd	%xmm1, %xmm4				/* rho_R*u_R*(SR-u_R) */
	movsd	%xmm5, %xmm8
	subsd	8(%rdx), %xmm8				/* SL - u_L */
	movsd	(%rdx), %xmm9				/* rho_L */
	movsd	%xmm9, %xmm10
	mulsd	%xmm8, %xmm10				/* rho_L*(SL-u_L) */
	movsd	%xmm9, %xmm11
	mulsd	8(%rdx), %xmm11				/* rho_L*u_L */
	mulsd	%xmm8, %xmm11				/* rho_L*u_L*(SL-u_L) */
	subsd	%xmm10, %xmm3				/* denominator */
	subsd	%xmm11, %xmm4
	addsd	32(%rdx), %xmm4				/* + p_L */
	subsd	32(%rsi), %xmm4				/* - p_R -> numerator */
	divsd	%xmm3, %xmm4				/* q_star */
	movsd	%xmm4, QSS(%rsp)
	/* p_star = rho_L*(SL-u_L)*(q_star-u_L) + p_L */
	mulsd	%xmm8, %xmm9				/* rho_L*(SL-u_L) */
	movsd	%xmm4, %xmm12
	subsd	8(%rdx), %xmm12				/* q_star - u_L */
	mulsd	%xmm12, %xmm9
	addsd	32(%rdx), %xmm9				/* p_star */
	movsd	%xmm9, PSS(%rsp)

	comisd	%xmm7, %xmm4
	jae	.hllc_KL				/* q_star >= 0: K = L */
	comisd	%xmm7, %xmm6
	jae	.hllc_KR				/* SR >= 0:     K = R */
	CP5	%rsp, FRS, %r9, 0			/* else F = F_R */
	jmp	.next_face

.hllc_KL:
	mov	%rdx, %r11				/* state K base pointer */
	lea	FLS(%rsp), %rdi				/* F_K */
	lea	ULS(%rsp), %r8				/* U_K */
	movsd	%xmm5, %xmm4				/* S = SL */
	jmp	.hllc_common
.hllc_KR:
	mov	%rsi, %r11
	lea	FRS(%rsp), %rdi
	lea	URS(%rsp), %r8
	movsd	%xmm6, %xmm4				/* S = SR */

.hllc_common:
	/* d = S - q_star ;  su = S - u_K */
	movsd	%xmm4, %xmm3
	subsd	QSS(%rsp), %xmm3			/* d */
	movsd	%xmm4, %xmm13
	subsd	8(%r11), %xmm13				/* su */
	/* U_star[0] = rho_K*su/d */
	movsd	(%r11), %xmm0
	mulsd	%xmm13, %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, USS(%rsp)
	/* U_star[1] = (rho_K*su/d)*q_star */
	mulsd	QSS(%rsp), %xmm0
	movsd	%xmm0, USS+8(%rsp)
	/* U_star[2] = rho_K*v_K*su/d */
	movsd	(%r11), %xmm0
	mulsd	16(%r11), %xmm0
	mulsd	%xmm13, %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, USS+16(%rsp)
	/* U_star[3] = rho_K*w_K*su/d */
	movsd	(%r11), %xmm0
	mulsd	24(%r11), %xmm0
	mulsd	%xmm13, %xmm0
	divsd	%xmm3, %xmm0
	movsd	%xmm0, USS+24(%rsp)
	/* U_star[4] = E_K*su/d + (p_star*q_star - p_K*u_K)/d */
	movsd	32(%r8), %xmm1				/* E_K = U_K[4] */
	mulsd	%xmm13, %xmm1
	divsd	%xmm3, %xmm1
	movsd	PSS(%rsp), %xmm2
	mulsd	QSS(%rsp), %xmm2			/* p_star*q_star */
	movsd	32(%r11), %xmm14			/* p_K */
	mulsd	8(%r11), %xmm14				/* p_K*u_K */
	subsd	%xmm14, %xmm2
	divsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm1
	movsd	%xmm1, USS+32(%rsp)

	/* F[v] = F_K[v] + S*(U_star[v] - U_K[v]) */
	xor	%eax, %eax
2:	movsd	USS(%rsp,%rax), %xmm0
	subsd	(%r8,%rax), %xmm0
	mulsd	%xmm4, %xmm0
	addsd	(%rdi,%rax), %xmm0
	movsd	%xmm0, (%r9,%rax)
	add	$8, %rax
	cmp	$40, %rax
	jb	2b
	jmp	.next_face

.copy_FL:
	CP5	%rsp, FLS, %r9, 0
	jmp	.next_face
.copy_FR:
	CP5	%rsp, FRS, %r9, 0
	jmp	.next_face

.zeroflux:
	xorpd	%xmm0, %xmm0
	movups	%xmm0, (%r9)
	movups	%xmm0, 16(%r9)
	movsd	%xmm0, 32(%r9)
	/* fall through */

.next_face:
	add	$56, %rdx
	add	$56, %rsi
	add	$8, %rcx
	add	$40, %r9
	dec	%r12
	jnz	.face_loop

	add	$FRAMESZ, %rsp
	pop	%r12
	pop	%rbx
	pop	%rbp
	ret

.size	spark_riemann, .-spark_riemann
