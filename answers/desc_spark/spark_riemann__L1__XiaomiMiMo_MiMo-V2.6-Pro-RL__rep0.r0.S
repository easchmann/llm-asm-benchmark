/* spark_riemann
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux);
 *
 * System V AMD64 arguments:
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 *
 * For face f (0 <= f <= n):
 *   L = qp of cell f-1   -> qp + 56*f
 *   R = qm of cell f     -> qm + 56*(f+1)
 *
 * Scratch stack layout (each side block is 128 bytes):
 *   0  rho      48 U0      88 F0        (L block)
 *   8  u        56 U1      96 F1
 *   16 v        64 U2     104 F2
 *   24 w        72 U3     112 F3
 *   32 p        80 U4     120 F4
 *   40 E
 *   R block: same layout shifted by 128
 *   256 SL, 264 SR, 272 tiny
 */

	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

/* --- continue with the next check unless 0 < LOC < tiny ----------- */
	.macro TINYSMEAR LOC
	movsd	\LOC, %xmm0
	ucomisd	%xmm5, %xmm0		/* LOC ? 0    */
	jbe	1f			/* not > 0    */
	ucomisd	%xmm0, %xmm7		/* tiny ? LOC */
	ja	.Lzero_flux		/* LOC < tiny */
1:
	.endm

/* --- build the 128 byte side block from the 7 doubles at SRC ------ */
	.macro BUILD_STATE SRC, DST
	movsd	0(\SRC), %xmm0		/* rho */
	movsd	8(\SRC), %xmm1		/* u   */
	movsd	16(\SRC), %xmm2		/* v   */
	movsd	24(\SRC), %xmm3		/* w   */
	movsd	32(\SRC), %xmm4		/* p   */
	movsd	48(\SRC), %xmm5		/* re  */
	/* u^2 + v^2 + w^2 */
	movapd	%xmm1, %xmm6
	mulsd	%xmm1, %xmm6
	movapd	%xmm2, %xmm7
	mulsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm6
	movapd	%xmm3, %xmm7
	mulsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm6
	/* E = 0.5*rho*(...) + re */
	movapd	%xmm0, %xmm8
	mulsd	.Lhalf(%rip), %xmm8
	mulsd	%xmm6, %xmm8
	addsd	%xmm5, %xmm8
	movsd	%xmm0, 0(\DST)
	movsd	%xmm1, 8(\DST)
	movsd	%xmm2, 16(\DST)
	movsd	%xmm3, 24(\DST)
	movsd	%xmm4, 32(\DST)
	movsd	%xmm8, 40(\DST)		/* E */
	/* U */
	movsd	%xmm0, 48(\DST)		/* U0 = rho */
	movapd	%xmm0, %xmm5
	mulsd	%xmm1, %xmm5
	movsd	%xmm5, 56(\DST)		/* U1 = rho*u */
	movapd	%xmm0, %xmm6
	mulsd	%xmm2, %xmm6
	movsd	%xmm6, 64(\DST)		/* U2 = rho*v */
	movapd	%xmm0, %xmm7
	mulsd	%xmm3, %xmm7
	movsd	%xmm7, 72(\DST)		/* U3 = rho*w */
	movsd	%xmm8, 80(\DST)		/* U4 = E */
	/* F */
	movsd	%xmm5, 88(\DST)		/* F0 = rho*u */
	movapd	%xmm5, %xmm6
	mulsd	%xmm1, %xmm6
	addsd	%xmm4, %xmm6
	movsd	%xmm6, 96(\DST)		/* F1 = rho*u*u + p */
	movapd	%xmm5, %xmm6
	mulsd	%xmm2, %xmm6
	movsd	%xmm6, 104(\DST)	/* F2 = rho*u*v */
	movapd	%xmm5, %xmm6
	mulsd	%xmm3, %xmm6
	movsd	%xmm6, 112(\DST)	/* F3 = rho*u*w */
	movapd	%xmm8, %xmm6
	addsd	%xmm4, %xmm6
	mulsd	%xmm1, %xmm6
	movsd	%xmm6, 120(\DST)	/* F4 = (E+p)*u */
	.endm

/* --- one component of the HLLE mixture --------------------------- */
	.macro HLLE_ONE FL, UL, FR, UR, OUT
	movapd	%xmm0, %xmm4
	mulsd	\FL(%rsp), %xmm4	/* SR*F_L */
	movapd	%xmm1, %xmm5
	mulsd	\FR(%rsp), %xmm5	/* SL*F_R */
	subsd	%xmm5, %xmm4
	movsd	\UR(%rsp), %xmm5
	subsd	\UL(%rsp), %xmm5	/* U_R - U_L */
	mulsd	%xmm2, %xmm5		/* SR*SL*(U_R - U_L) */
	addsd	%xmm5, %xmm4
	divsd	%xmm3, %xmm4		/* / (SR - SL) */
	movsd	%xmm4, \OUT(%r14)
	.endm

spark_riemann:
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$320, %rsp

	movq	%rsi, %rbx		/* R state (qm) */
	movq	%rdx, %r12		/* L state (qp) */
	movq	%rcx, %r13		/* shock[f] */
	movq	%r9, %r14		/* flux[5*f] */
	leaq	1(%rdi), %r15		/* number of faces = n+1 */
	movq	%r8, %r10		/* hybrid */
	movsd	%xmm0, 272(%rsp)	/* tiny */
	addq	$56, %rbx		/* first R state is qm of cell 0 */

.Lloop:
	/* ---- guard: 0 < any of rho_L,rho_R,p_L,p_R < tiny ? ---------- */
	xorpd	%xmm5, %xmm5
	movsd	272(%rsp), %xmm7
	TINYSMEAR 0(%r12)
	TINYSMEAR 0(%rbx)
	TINYSMEAR 32(%r12)
	TINYSMEAR 32(%rbx)

	/* ---- side blocks: L at (%rsp), R at 128(%rsp) --------------- */
	movq	%rsp, %rdi
	BUILD_STATE %r12, %rdi
	leaq	128(%rsp), %rdi
	BUILD_STATE %rbx, %rdi

	/* ---- sound speeds ------------------------------------------ */
	movsd	40(%r12), %xmm0		/* gamma_L */
	mulsd	32(%rsp), %xmm0
	divsd	0(%rsp), %xmm0
	sqrtsd	%xmm0, %xmm0		/* c_L */
	movsd	40(%rbx), %xmm1		/* gamma_R */
	mulsd	160(%rsp), %xmm1
	divsd	128(%rsp), %xmm1
	sqrtsd	%xmm1, %xmm1		/* c_R */

	/* ---- SL = min(u_L-c_L, u_R-c_R) ---------------------------- */
	movsd	8(%rsp), %xmm2
	subsd	%xmm0, %xmm2
	movsd	136(%rsp), %xmm3
	subsd	%xmm1, %xmm3
	minsd	%xmm2, %xmm3
	movsd	%xmm3, 256(%rsp)
	/* ---- SR = max(u_L+c_L, u_R+c_R) ---------------------------- */
	movsd	8(%rsp), %xmm2
	addsd	%xmm0, %xmm2
	movsd	136(%rsp), %xmm3
	addsd	%xmm1, %xmm3
	maxsd	%xmm2, %xmm3
	movsd	%xmm3, 264(%rsp)

	/* ---- solver choice ---------------------------------------- */
	testq	%r10, %r10
	je	.Lhllc
	cmpq	$0, 0(%r13)
	jne	.Lhlle
	cmpq	$0, 8(%r13)
	jne	.Lhlle

/* ====================== HLLC ================================= */
.Lhllc:
	xorpd	%xmm5, %xmm5
	movsd	256(%rsp), %xmm2	/* SL */
	ucomisd	%xmm5, %xmm2		/* SL ? 0 */
	jae	.Lcopy_FL		/* SL >= 0 -> F_L */

	movsd	136(%rsp), %xmm0	/* u_R */
	movsd	264(%rsp), %xmm1	/* SR */
	subsd	%xmm0, %xmm1		/* SR - u_R */
	movsd	184(%rsp), %xmm3	/* rho_R*u_R */
	mulsd	%xmm1, %xmm3
	movsd	8(%rsp), %xmm4		/* u_L */
	movsd	256(%rsp), %xmm5	/* SL */
	subsd	%xmm4, %xmm5		/* SL - u_L */
	movsd	56(%rsp), %xmm6		/* rho_L*u_L */
	mulsd	%xmm5, %xmm6
	subsd	%xmm6, %xmm3
	addsd	32(%rsp), %xmm3
	subsd	160(%rsp), %xmm3	/* numerator */
	movsd	128(%rsp), %xmm6	/* rho_R */
	mulsd	%xmm1, %xmm6
	movsd	0(%rsp), %xmm7		/* rho_L */
	mulsd	%xmm5, %xmm7
	subsd	%xmm7, %xmm6		/* denominator */
	divsd	%xmm6, %xmm3		/* qs */

	movsd	0(%rsp), %xmm9		/* rho_L */
	mulsd	%xmm5, %xmm9
	movapd	%xmm3, %xmm10
	subsd	%xmm4, %xmm10		/* qs - u_L */
	mulsd	%xmm10, %xmm9
	addsd	32(%rsp), %xmm9		/* ps */

	xorpd	%xmm11, %xmm11
	ucomisd	%xmm11, %xmm3		/* qs ? 0 */
	jae	.Lk_L
	movsd	264(%rsp), %xmm12	/* SR */
	ucomisd	%xmm11, %xmm12		/* SR ? 0 */
	jae	.Lk_R
	jmp	.Lcopy_FR		/* SR < 0 -> F_R */

.Lk_L:
	movq	%rsp, %rsi
	movsd	256(%rsp), %xmm13	/* S = SL */
	jmp	.Lhllc_star
.Lk_R:
	leaq	128(%rsp), %rsi
	movsd	264(%rsp), %xmm13	/* S = SR */

.Lhllc_star:
	movsd	8(%rsi), %xmm0		/* u_K */
	movapd	%xmm13, %xmm1
	subsd	%xmm0, %xmm1		/* t = S - u_K */
	movsd	0(%rsi), %xmm2		/* rho_K */
	mulsd	%xmm1, %xmm2
	movapd	%xmm13, %xmm4
	subsd	%xmm3, %xmm4		/* d = S - qs */
	divsd	%xmm4, %xmm2		/* Us0 = rho_K*t/d */
	movapd	%xmm2, %xmm5
	mulsd	%xmm3, %xmm5		/* Us1 = Us0*qs */
	movsd	0(%rsi), %xmm6
	mulsd	16(%rsi), %xmm6		/* rho_K*v_K */
	mulsd	%xmm1, %xmm6
	divsd	%xmm4, %xmm6		/* Us2 */
	movsd	0(%rsi), %xmm7
	mulsd	24(%rsi), %xmm7		/* rho_K*w_K */
	mulsd	%xmm1, %xmm7
	divsd	%xmm4, %xmm7		/* Us3 */
	movsd	40(%rsi), %xmm8		/* E_K */
	mulsd	%xmm1, %xmm8
	divsd	%xmm4, %xmm8		/* E_K*t/d */
	movapd	%xmm9, %xmm10
	mulsd	%xmm3, %xmm10		/* ps*qs */
	movsd	32(%rsi), %xmm11	/* p_K */
	mulsd	%xmm0, %xmm11		/* p_K*u_K */
	subsd	%xmm11, %xmm10
	divsd	%xmm4, %xmm10
	addsd	%xmm10, %xmm8		/* Us4 */

	/* F = F_K + S*(Us - U_K) */
	movapd	%xmm2, %xmm12
	subsd	48(%rsi), %xmm12
	mulsd	%xmm13, %xmm12
	addsd	88(%rsi), %xmm12
	movsd	%xmm12, 0(%r14)

	movapd	%xmm5, %xmm12
	subsd	56(%rsi), %xmm12
	mulsd	%xmm13, %xmm12
	addsd	96(%rsi), %xmm12
	movsd	%xmm12, 8(%r14)

	movapd	%xmm6, %xmm12
	subsd	64(%rsi), %xmm12
	mulsd	%xmm13, %xmm12
	addsd	104(%rsi), %xmm12
	movsd	%xmm12, 16(%r14)

	movapd	%xmm7, %xmm12
	subsd	72(%rsi), %xmm12
	mulsd	%xmm13, %xmm12
	addsd	112(%rsi), %xmm12
	movsd	%xmm12, 24(%r14)

	movapd	%xmm8, %xmm12
	subsd	80(%rsi), %xmm12
	mulsd	%xmm13, %xmm12
	addsd	120(%rsi), %xmm12
	movsd	%xmm12, 32(%r14)

	jmp	.Lnext

/* ====================== HLLE ================================== */
.Lhlle:
	xorpd	%xmm5, %xmm5
	movsd	256(%rsp), %xmm1	/* SL */
	ucomisd	%xmm5, %xmm1		/* SL ? 0 */
	ja	.Lcopy_FL		/* SL > 0 -> F_L */
	movsd	264(%rsp), %xmm0	/* SR */
	ucomisd	%xmm5, %xmm0		/* SR ? 0 */
	jb	.Lcopy_FR		/* SR < 0 -> F_R */

	movsd	264(%rsp), %xmm0	/* SR */
	movsd	256(%rsp), %xmm1	/* SL */
	movapd	%xmm0, %xmm2
	mulsd	%xmm1, %xmm2		/* SR*SL */
	movapd	%xmm0, %xmm3
	subsd	%xmm1, %xmm3		/* SR - SL */

	HLLE_ONE 88, 48, 216, 176, 0
	HLLE_ONE 96, 56, 224, 184, 8
	HLLE_ONE 104, 64, 232, 192, 16
	HLLE_ONE 112, 72, 240, 200, 24
	HLLE_ONE 120, 80, 248, 208, 32

	jmp	.Lnext

/* ====================== trivial copies ======================== */
.Lcopy_FL:
	movsd	88(%rsp), %xmm0
	movsd	%xmm0, 0(%r14)
	movsd	96(%rsp), %xmm0
	movsd	%xmm0, 8(%r14)
	movsd	104(%rsp), %xmm0
	movsd	%xmm0, 16(%r14)
	movsd	112(%rsp), %xmm0
	movsd	%xmm0, 24(%r14)
	movsd	120(%rsp), %xmm0
	movsd	%xmm0, 32(%r14)
	jmp	.Lnext

.Lcopy_FR:
	movsd	216(%rsp), %xmm0
	movsd	%xmm0, 0(%r14)
	movsd	224(%rsp), %xmm0
	movsd	%xmm0, 8(%r14)
	movsd	232(%rsp), %xmm0
	movsd	%xmm0, 16(%r14)
	movsd	240(%rsp), %xmm0
	movsd	%xmm0, 24(%r14)
	movsd	248(%rsp), %xmm0
	movsd	%xmm0, 32(%r14)
	jmp	.Lnext

.Lzero_flux:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r14)
	movsd	%xmm0, 8(%r14)
	movsd	%xmm0, 16(%r14)
	movsd	%xmm0, 24(%r14)
	movsd	%xmm0, 32(%r14)

.Lnext:
	addq	$56, %r12
	addq	$56, %rbx
	addq	$8, %r13
	addq	$40, %r14
	decq	%r15
	jne	.Lloop

	addq	$320, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	ret

	.size	spark_riemann, .-spark_riemann

	.section	.rodata
	.align 8
.Lhalf:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
