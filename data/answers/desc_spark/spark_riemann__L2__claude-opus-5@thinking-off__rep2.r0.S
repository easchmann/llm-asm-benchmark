/*
 * spark_riemann: HLLC Riemann solver with HLLE switch.
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 *   rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 *   xmm0 = tiny, r9 = flux
 *
 * x86-64 System V, GNU as, AT&T syntax.  SSE2 only.
 */

	.section	.rodata
	.align	8
.LC_half:
	.double	0.5

	.text
	.globl	spark_riemann
	.type	spark_riemann, @function

/*
 * Stack frame (offsets from %rsp after the prologue):
 *     0 .. 39    F_L[5]
 *    40 .. 79    F_R[5]
 *    80 ..119    U_L[5]
 *   120 ..159    U_R[5]
 *   160          tiny
 *   168          S_L
 *   176          S_R
 *   184          q*
 *   192          p*
 *   200          rhoL,uL,vL,wL,pL,EL   (+0,+8,+16,+24,+32,+40)
 *   248          rhoR,uR,vR,wR,pR,ER   (+0,+8,+16,+24,+32,+40)
 *   296          N_L
 *   304          N_R
 */

spark_riemann:
	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	subq	$392, %rsp

	movsd	%xmm0, 160(%rsp)	/* tiny */

	leaq	56(%rsi), %r11		/* &qm[7*(f+1)], f = 0 */
	movq	%rdx, %rbx		/* &qp[7*f],     f = 0 */
	movq	%rcx, %r12		/* &shock[f]            */
	movq	%r9,  %r13		/* &flux[5*f]           */
	xorl	%r10d, %r10d		/* f = 0 */

/* ======================= face loop ======================= */
.Lloop:
	/* ---- small density / pressure test ---- */
	movsd	(%rbx), %xmm1
	minsd	32(%rbx), %xmm1
	movsd	(%r11), %xmm3
	minsd	32(%r11), %xmm3
	minsd	%xmm3, %xmm1		/* min(rhoL,pL,rhoR,pR) */
	movsd	160(%rsp), %xmm0
	comisd	%xmm1, %xmm0		/* tiny > min ? */
	ja	.Lzero

	/* ================= left state (qp of cell f-1) ================= */
	movsd	(%rbx),   %xmm8		/* rho */
	movsd	8(%rbx),  %xmm9		/* u   */
	movsd	16(%rbx), %xmm10	/* v   */
	movsd	24(%rbx), %xmm11	/* w   */
	movsd	32(%rbx), %xmm12	/* p   */
	movsd	%xmm8,  200(%rsp)
	movsd	%xmm9,  208(%rsp)
	movsd	%xmm10, 216(%rsp)
	movsd	%xmm11, 224(%rsp)
	movsd	%xmm12, 232(%rsp)

	/* E = 0.5*rho*(u^2+v^2+w^2) + eps */
	movapd	%xmm9, %xmm0
	mulsd	%xmm0, %xmm0
	movapd	%xmm10, %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movapd	%xmm11, %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	%xmm8, %xmm0
	mulsd	.LC_half(%rip), %xmm0
	addsd	48(%rbx), %xmm0		/* E_L */
	movsd	%xmm0, 240(%rsp)

	/* U_L */
	movsd	%xmm8, 80(%rsp)
	movapd	%xmm8, %xmm2
	mulsd	%xmm9, %xmm2		/* rho*u */
	movsd	%xmm2, 88(%rsp)
	movapd	%xmm8, %xmm3
	mulsd	%xmm10, %xmm3
	movsd	%xmm3, 96(%rsp)
	movapd	%xmm8, %xmm3
	mulsd	%xmm11, %xmm3
	movsd	%xmm3, 104(%rsp)
	movsd	%xmm0, 112(%rsp)

	/* F_L */
	movsd	%xmm2, 0(%rsp)
	movapd	%xmm2, %xmm5
	mulsd	%xmm9, %xmm5
	addsd	%xmm12, %xmm5
	movsd	%xmm5, 8(%rsp)
	movapd	%xmm2, %xmm5
	mulsd	%xmm10, %xmm5
	movsd	%xmm5, 16(%rsp)
	movapd	%xmm2, %xmm5
	mulsd	%xmm11, %xmm5
	movsd	%xmm5, 24(%rsp)
	movapd	%xmm0, %xmm5
	addsd	%xmm12, %xmm5
	mulsd	%xmm9, %xmm5
	movsd	%xmm5, 32(%rsp)

	/* c_L and u_L -+ c_L */
	movsd	40(%rbx), %xmm6		/* gamma */
	mulsd	%xmm12, %xmm6
	divsd	%xmm8, %xmm6
	sqrtsd	%xmm6, %xmm6		/* c_L */
	movapd	%xmm9, %xmm14
	subsd	%xmm6, %xmm14		/* u_L - c_L */
	movapd	%xmm9, %xmm15
	addsd	%xmm6, %xmm15		/* u_L + c_L */

	/* ================= right state (qm of cell f) ================= */
	movsd	(%r11),   %xmm8
	movsd	8(%r11),  %xmm9
	movsd	16(%r11), %xmm10
	movsd	24(%r11), %xmm11
	movsd	32(%r11), %xmm12
	movsd	%xmm8,  248(%rsp)
	movsd	%xmm9,  256(%rsp)
	movsd	%xmm10, 264(%rsp)
	movsd	%xmm11, 272(%rsp)
	movsd	%xmm12, 280(%rsp)

	movapd	%xmm9, %xmm0
	mulsd	%xmm0, %xmm0
	movapd	%xmm10, %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	movapd	%xmm11, %xmm1
	mulsd	%xmm1, %xmm1
	addsd	%xmm1, %xmm0
	mulsd	%xmm8, %xmm0
	mulsd	.LC_half(%rip), %xmm0
	addsd	48(%r11), %xmm0		/* E_R */
	movsd	%xmm0, 288(%rsp)

	movsd	%xmm8, 120(%rsp)
	movapd	%xmm8, %xmm2
	mulsd	%xmm9, %xmm2
	movsd	%xmm2, 128(%rsp)
	movapd	%xmm8, %xmm3
	mulsd	%xmm10, %xmm3
	movsd	%xmm3, 136(%rsp)
	movapd	%xmm8, %xmm3
	mulsd	%xmm11, %xmm3
	movsd	%xmm3, 144(%rsp)
	movsd	%xmm0, 152(%rsp)

	movsd	%xmm2, 40(%rsp)
	movapd	%xmm2, %xmm5
	mulsd	%xmm9, %xmm5
	addsd	%xmm12, %xmm5
	movsd	%xmm5, 48(%rsp)
	movapd	%xmm2, %xmm5
	mulsd	%xmm10, %xmm5
	movsd	%xmm5, 56(%rsp)
	movapd	%xmm2, %xmm5
	mulsd	%xmm11, %xmm5
	movsd	%xmm5, 64(%rsp)
	movapd	%xmm0, %xmm5
	addsd	%xmm12, %xmm5
	mulsd	%xmm9, %xmm5
	movsd	%xmm5, 72(%rsp)

	movsd	40(%r11), %xmm6
	mulsd	%xmm12, %xmm6
	divsd	%xmm8, %xmm6
	sqrtsd	%xmm6, %xmm6		/* c_R */
	movapd	%xmm9, %xmm7
	subsd	%xmm6, %xmm7
	minsd	%xmm7, %xmm14		/* S_L */
	movapd	%xmm9, %xmm7
	addsd	%xmm6, %xmm7
	maxsd	%xmm7, %xmm15		/* S_R */
	movsd	%xmm14, 168(%rsp)
	movsd	%xmm15, 176(%rsp)

	/* ================= q* and p* ================= */
	movapd	%xmm14, %xmm0
	subsd	208(%rsp), %xmm0	/* N_L = S_L - u_L */
	movapd	%xmm15, %xmm1
	subsd	256(%rsp), %xmm1	/* N_R = S_R - u_R */
	movsd	%xmm0, 296(%rsp)
	movsd	%xmm1, 304(%rsp)

	movapd	%xmm1, %xmm2
	mulsd	248(%rsp), %xmm2	/* rhoR*N_R */
	movapd	%xmm0, %xmm3
	mulsd	200(%rsp), %xmm3	/* rhoL*N_L */
	movapd	%xmm2, %xmm4
	subsd	%xmm3, %xmm4		/* denominator */

	mulsd	256(%rsp), %xmm2	/* rhoR*N_R*u_R */
	mulsd	208(%rsp), %xmm3	/* rhoL*N_L*u_L */
	subsd	%xmm3, %xmm2
	addsd	232(%rsp), %xmm2
	subsd	280(%rsp), %xmm2	/* numerator */
	divsd	%xmm4, %xmm2		/* q* */
	movsd	%xmm2, 184(%rsp)

	movapd	%xmm2, %xmm5
	subsd	208(%rsp), %xmm5	/* q* - u_L */
	mulsd	%xmm0, %xmm5
	mulsd	200(%rsp), %xmm5
	addsd	232(%rsp), %xmm5	/* p* */
	movsd	%xmm5, 192(%rsp)

	/* ================= choose solver ================= */
	testq	%r8, %r8
	jz	.Lhllc
	movq	(%r12), %rax
	orq	8(%r12), %rax
	jnz	.Lhlle

/* ------------------------- HLLC ------------------------- */
.Lhllc:
	xorpd	%xmm1, %xmm1
	movsd	168(%rsp), %xmm0	/* S_L */
	comisd	%xmm1, %xmm0
	jae	.LcopyFL		/* S_L >= 0 */
	movsd	184(%rsp), %xmm2	/* q* */
	comisd	%xmm1, %xmm2
	jae	.Lstar_L		/* q* >= 0 */
	movsd	176(%rsp), %xmm3	/* S_R */
	comisd	%xmm1, %xmm3
	jae	.Lstar_R		/* S_R >= 0 */
	jmp	.LcopyFR

.Lstar_L:
	movl	$200, %eax		/* primitives base */
	movl	$80,  %ebp		/* U base          */
	movl	$0,   %edx		/* F base          */
	movsd	168(%rsp), %xmm0	/* S   */
	movsd	296(%rsp), %xmm1	/* N   */
	jmp	.Lstar

.Lstar_R:
	movl	$248, %eax
	movl	$120, %ebp
	movl	$40,  %edx
	movsd	176(%rsp), %xmm0
	movsd	304(%rsp), %xmm1

.Lstar:
	movapd	%xmm0, %xmm2
	subsd	184(%rsp), %xmm2	/* D = S - q* */
	movsd	(%rsp,%rax), %xmm3	/* rho */
	mulsd	%xmm1, %xmm3
	divsd	%xmm2, %xmm3		/* t = rho*N/D */

	/* component 0 */
	movapd	%xmm3, %xmm4
	subsd	(%rsp,%rbp), %xmm4
	mulsd	%xmm0, %xmm4
	addsd	(%rsp,%rdx), %xmm4
	movsd	%xmm4, (%r13)

	/* component 1 */
	movapd	%xmm3, %xmm4
	mulsd	184(%rsp), %xmm4
	subsd	8(%rsp,%rbp), %xmm4
	mulsd	%xmm0, %xmm4
	addsd	8(%rsp,%rdx), %xmm4
	movsd	%xmm4, 8(%r13)

	/* component 2 */
	movapd	%xmm3, %xmm4
	mulsd	16(%rsp,%rax), %xmm4
	subsd	16(%rsp,%rbp), %xmm4
	mulsd	%xmm0, %xmm4
	addsd	16(%rsp,%rdx), %xmm4
	movsd	%xmm4, 16(%r13)

	/* component 3 */
	movapd	%xmm3, %xmm4
	mulsd	24(%rsp,%rax), %xmm4
	subsd	24(%rsp,%rbp), %xmm4
	mulsd	%xmm0, %xmm4
	addsd	24(%rsp,%rdx), %xmm4
	movsd	%xmm4, 24(%r13)

	/* component 4 : (E*N + p* q* - p u)/D */
	movsd	40(%rsp,%rax), %xmm5	/* E */
	mulsd	%xmm1, %xmm5
	movsd	192(%rsp), %xmm6	/* p* */
	mulsd	184(%rsp), %xmm6
	addsd	%xmm6, %xmm5
	movsd	32(%rsp,%rax), %xmm6	/* p */
	mulsd	8(%rsp,%rax), %xmm6	/* p*u */
	subsd	%xmm6, %xmm5
	divsd	%xmm2, %xmm5
	subsd	32(%rsp,%rbp), %xmm5
	mulsd	%xmm0, %xmm5
	addsd	32(%rsp,%rdx), %xmm5
	movsd	%xmm5, 32(%r13)
	jmp	.Lnext

/* ------------------------- HLLE ------------------------- */
.Lhlle:
	xorpd	%xmm1, %xmm1
	movsd	168(%rsp), %xmm0	/* S_L */
	comisd	%xmm1, %xmm0
	ja	.LcopyFL		/* S_L > 0 */
	movsd	176(%rsp), %xmm2	/* S_R */
	comisd	%xmm1, %xmm2
	jb	.LcopyFR		/* S_R < 0 */

	movapd	%xmm2, %xmm3
	subsd	%xmm0, %xmm3		/* S_R - S_L */
	movapd	%xmm2, %xmm4
	mulsd	%xmm0, %xmm4		/* S_R*S_L   */
	xorl	%eax, %eax
.Lhlle_loop:
	movsd	(%rsp,%rax,8), %xmm5	/* F_L */
	mulsd	%xmm2, %xmm5
	movsd	40(%rsp,%rax,8), %xmm6	/* F_R */
	mulsd	%xmm0, %xmm6
	subsd	%xmm6, %xmm5
	movsd	120(%rsp,%rax,8), %xmm7	/* U_R */
	subsd	80(%rsp,%rax,8), %xmm7	/* U_R - U_L */
	mulsd	%xmm4, %xmm7
	addsd	%xmm7, %xmm5
	divsd	%xmm3, %xmm5
	movsd	%xmm5, (%r13,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jb	.Lhlle_loop
	jmp	.Lnext

/* ---------------------- plain copies ---------------------- */
.LcopyFL:
	movsd	0(%rsp), %xmm0
	movsd	%xmm0, 0(%r13)
	movsd	8(%rsp), %xmm0
	movsd	%xmm0, 8(%r13)
	movsd	16(%rsp), %xmm0
	movsd	%xmm0, 16(%r13)
	movsd	24(%rsp), %xmm0
	movsd	%xmm0, 24(%r13)
	movsd	32(%rsp), %xmm0
	movsd	%xmm0, 32(%r13)
	jmp	.Lnext

.LcopyFR:
	movsd	40(%rsp), %xmm0
	movsd	%xmm0, 0(%r13)
	movsd	48(%rsp), %xmm0
	movsd	%xmm0, 8(%r13)
	movsd	56(%rsp), %xmm0
	movsd	%xmm0, 16(%r13)
	movsd	64(%rsp), %xmm0
	movsd	%xmm0, 24(%r13)
	movsd	72(%rsp), %xmm0
	movsd	%xmm0, 32(%r13)
	jmp	.Lnext

.Lzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, 0(%r13)
	movsd	%xmm0, 8(%r13)
	movsd	%xmm0, 16(%r13)
	movsd	%xmm0, 24(%r13)
	movsd	%xmm0, 32(%r13)

.Lnext:
	addq	$56, %rbx
	addq	$56, %r11
	addq	$8,  %r12
	addq	$40, %r13
	incq	%r10
	cmpq	%rdi, %r10
	jle	.Lloop

	addq	$392, %rsp
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret

	.size	spark_riemann, .-spark_riemann
	.section	.note.GNU-stack,"",@progbits
