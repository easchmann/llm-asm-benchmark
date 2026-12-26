/* spark_riemann: HLLC Riemann solver with HLLE switch
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 * rdi=n  rsi=qm  rdx=qp  rcx=shock  r8=hybrid  xmm0=tiny  r9=flux
 *
 * Stack scratch frame (rsp relative):
 *     0..32   U_L[5]
 *    40..72   F_L[5]
 *    80..112  U_R[5]
 *   120..152  F_R[5]
 *   160..192  U*_L[5]
 *   200..232  U*_R[5]
 *   240       tiny
 *   248       S_L
 *   256       S_R
 *   264       q*
 *   272       p*
 *   280       N_L
 *   288       N_R
 *   296       rho_L*N_L
 *   304       rho_R*N_R
 */

	.section .rodata
	.align 8
.Lhalf:
	.double 0.5

	.text
	.globl	spark_riemann
	.type	spark_riemann, @function
spark_riemann:
	push	%rbp
	mov	%rsp, %rbp
	sub	$320, %rsp

	movsd	%xmm0, 240(%rsp)	/* tiny */

	mov	%rdx, %r10		/* L ptr = qp + 56*f, f=0 */
	lea	56(%rsi), %r11		/* R ptr = qm + 56*(f+1), f=0 */
	add	$1, %rdi		/* face count = n+1 */

.Lface:
	/* ---------------- load left state ---------------- */
	movsd	0(%r10), %xmm0		/* rhoL */
	movsd	8(%r10), %xmm1		/* uL   */
	movsd	16(%r10), %xmm2		/* vL   */
	movsd	24(%r10), %xmm3		/* wL   */
	movsd	32(%r10), %xmm4		/* pL   */
	movsd	40(%r10), %xmm5		/* gL   */
	movsd	48(%r10), %xmm6		/* epsL */
	/* ---------------- load right state --------------- */
	movsd	0(%r11), %xmm7		/* rhoR */
	movsd	8(%r11), %xmm8		/* uR   */
	movsd	16(%r11), %xmm9		/* vR   */
	movsd	24(%r11), %xmm10	/* wR   */
	movsd	32(%r11), %xmm11	/* pR   */
	movsd	40(%r11), %xmm12	/* gR   */
	movsd	48(%r11), %xmm13	/* epsR */

	/* ------------- validity (0 < x < tiny) ----------- */
	xorpd	%xmm14, %xmm14
	movsd	240(%rsp), %xmm15
	comisd	%xmm14, %xmm0
	jbe	1f
	comisd	%xmm15, %xmm0
	jb	.Lzero
1:	comisd	%xmm14, %xmm4
	jbe	2f
	comisd	%xmm15, %xmm4
	jb	.Lzero
2:	comisd	%xmm14, %xmm7
	jbe	3f
	comisd	%xmm15, %xmm7
	jb	.Lzero
3:	comisd	%xmm14, %xmm11
	jbe	4f
	comisd	%xmm15, %xmm11
	jb	.Lzero
4:

	/* ---------------- sound speeds ------------------- */
	mulsd	%xmm4, %xmm5		/* gL*pL */
	divsd	%xmm0, %xmm5		/* aL^2  */
	sqrtsd	%xmm5, %xmm5		/* cL    */
	mulsd	%xmm11, %xmm12		/* gR*pR */
	divsd	%xmm7, %xmm12		/* aR^2  */
	sqrtsd	%xmm12, %xmm12		/* cR    */

	/* S_L = min(uL-cL, uR-cR) */
	movapd	%xmm1, %xmm14
	subsd	%xmm5, %xmm14
	movapd	%xmm8, %xmm15
	subsd	%xmm12, %xmm15
	minsd	%xmm15, %xmm14
	movsd	%xmm14, 248(%rsp)
	/* S_R = max(uL+cL, uR+cR) */
	addsd	%xmm1, %xmm5
	addsd	%xmm8, %xmm12
	maxsd	%xmm12, %xmm5
	movsd	%xmm5, 256(%rsp)

	/* ---------------- total energies ----------------- */
	movapd	%xmm1, %xmm15
	mulsd	%xmm15, %xmm15
	movapd	%xmm2, %xmm14
	mulsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm15
	movapd	%xmm3, %xmm14
	mulsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm15
	mulsd	%xmm0, %xmm15
	mulsd	.Lhalf(%rip), %xmm15
	addsd	%xmm6, %xmm15
	movapd	%xmm15, %xmm6		/* E_L */

	movapd	%xmm8, %xmm15
	mulsd	%xmm15, %xmm15
	movapd	%xmm9, %xmm14
	mulsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm15
	movapd	%xmm10, %xmm14
	mulsd	%xmm14, %xmm14
	addsd	%xmm14, %xmm15
	mulsd	%xmm7, %xmm15
	mulsd	.Lhalf(%rip), %xmm15
	addsd	%xmm13, %xmm15
	movapd	%xmm15, %xmm13		/* E_R */

	/* ---------------- U_L and F_L -------------------- */
	movsd	%xmm0, 0(%rsp)			/* rhoL */
	movapd	%xmm0, %xmm14
	mulsd	%xmm1, %xmm14			/* rhoL*uL */
	movsd	%xmm14, 8(%rsp)
	movsd	%xmm14, 40(%rsp)
	movapd	%xmm0, %xmm15
	mulsd	%xmm2, %xmm15
	movsd	%xmm15, 16(%rsp)		/* rhoL*vL */
	movapd	%xmm0, %xmm15
	mulsd	%xmm3, %xmm15
	movsd	%xmm15, 24(%rsp)		/* rhoL*wL */
	movsd	%xmm6, 32(%rsp)			/* E_L */
	movapd	%xmm14, %xmm15
	mulsd	%xmm1, %xmm15
	addsd	%xmm4, %xmm15
	movsd	%xmm15, 48(%rsp)		/* rhoL*uL*uL+pL */
	movapd	%xmm14, %xmm15
	mulsd	%xmm2, %xmm15
	movsd	%xmm15, 56(%rsp)
	movapd	%xmm14, %xmm15
	mulsd	%xmm3, %xmm15
	movsd	%xmm15, 64(%rsp)
	movapd	%xmm6, %xmm15
	addsd	%xmm4, %xmm15
	mulsd	%xmm1, %xmm15
	movsd	%xmm15, 72(%rsp)		/* (E_L+pL)*uL */

	/* ---------------- U_R and F_R -------------------- */
	movsd	%xmm7, 80(%rsp)
	movapd	%xmm7, %xmm14
	mulsd	%xmm8, %xmm14			/* rhoR*uR */
	movsd	%xmm14, 88(%rsp)
	movsd	%xmm14, 120(%rsp)
	movapd	%xmm7, %xmm15
	mulsd	%xmm9, %xmm15
	movsd	%xmm15, 96(%rsp)
	movapd	%xmm7, %xmm15
	mulsd	%xmm10, %xmm15
	movsd	%xmm15, 104(%rsp)
	movsd	%xmm13, 112(%rsp)		/* E_R */
	movapd	%xmm14, %xmm15
	mulsd	%xmm8, %xmm15
	addsd	%xmm11, %xmm15
	movsd	%xmm15, 128(%rsp)
	movapd	%xmm14, %xmm15
	mulsd	%xmm9, %xmm15
	movsd	%xmm15, 136(%rsp)
	movapd	%xmm14, %xmm15
	mulsd	%xmm10, %xmm15
	movsd	%xmm15, 144(%rsp)
	movapd	%xmm13, %xmm15
	addsd	%xmm11, %xmm15
	mulsd	%xmm8, %xmm15
	movsd	%xmm15, 152(%rsp)

	/* ------------- N_s, q*, p* ----------------------- */
	movsd	248(%rsp), %xmm14
	subsd	%xmm1, %xmm14			/* N_L = S_L - uL */
	movsd	256(%rsp), %xmm15
	subsd	%xmm8, %xmm15			/* N_R = S_R - uR */
	movsd	%xmm14, 280(%rsp)
	movsd	%xmm15, 288(%rsp)

	movapd	%xmm15, %xmm12
	mulsd	88(%rsp), %xmm12		/* rhoR*uR*N_R */
	movapd	%xmm14, %xmm13
	mulsd	8(%rsp), %xmm13			/* rhoL*uL*N_L */
	subsd	%xmm13, %xmm12
	addsd	%xmm4, %xmm12
	subsd	%xmm11, %xmm12			/* numerator */

	movapd	%xmm14, %xmm6
	mulsd	%xmm0, %xmm6			/* rhoL*N_L */
	movsd	%xmm6, 296(%rsp)
	movapd	%xmm15, %xmm13
	mulsd	%xmm7, %xmm13			/* rhoR*N_R */
	movsd	%xmm13, 304(%rsp)
	subsd	%xmm6, %xmm13			/* denominator */
	divsd	%xmm13, %xmm12			/* q* */
	movsd	%xmm12, 264(%rsp)

	movapd	%xmm12, %xmm13
	subsd	%xmm1, %xmm13
	mulsd	%xmm6, %xmm13
	addsd	%xmm4, %xmm13			/* p* */
	movsd	%xmm13, 272(%rsp)

	/* ---------------- U*_L -------------------------- */
	movsd	248(%rsp), %xmm13
	subsd	%xmm12, %xmm13			/* D_L = S_L - q* */
	movsd	296(%rsp), %xmm15
	divsd	%xmm13, %xmm15			/* rhoL*N_L/D_L */
	movsd	%xmm15, 160(%rsp)
	mulsd	%xmm12, %xmm15
	movsd	%xmm15, 168(%rsp)
	movsd	16(%rsp), %xmm15
	mulsd	%xmm14, %xmm15
	divsd	%xmm13, %xmm15
	movsd	%xmm15, 176(%rsp)
	movsd	24(%rsp), %xmm15
	mulsd	%xmm14, %xmm15
	divsd	%xmm13, %xmm15
	movsd	%xmm15, 184(%rsp)
	movsd	32(%rsp), %xmm15		/* E_L */
	mulsd	%xmm14, %xmm15
	movsd	272(%rsp), %xmm6
	mulsd	%xmm12, %xmm6
	addsd	%xmm6, %xmm15
	movapd	%xmm4, %xmm6
	mulsd	%xmm1, %xmm6
	subsd	%xmm6, %xmm15
	divsd	%xmm13, %xmm15
	movsd	%xmm15, 192(%rsp)

	/* ---------------- U*_R -------------------------- */
	movsd	256(%rsp), %xmm13
	subsd	%xmm12, %xmm13			/* D_R = S_R - q* */
	movsd	288(%rsp), %xmm14		/* N_R */
	movsd	304(%rsp), %xmm15
	divsd	%xmm13, %xmm15
	movsd	%xmm15, 200(%rsp)
	mulsd	%xmm12, %xmm15
	movsd	%xmm15, 208(%rsp)
	movsd	96(%rsp), %xmm15
	mulsd	%xmm14, %xmm15
	divsd	%xmm13, %xmm15
	movsd	%xmm15, 216(%rsp)
	movsd	104(%rsp), %xmm15
	mulsd	%xmm14, %xmm15
	divsd	%xmm13, %xmm15
	movsd	%xmm15, 224(%rsp)
	movsd	112(%rsp), %xmm15		/* E_R */
	mulsd	%xmm14, %xmm15
	movsd	272(%rsp), %xmm6
	mulsd	%xmm12, %xmm6
	addsd	%xmm6, %xmm15
	movapd	%xmm11, %xmm6
	mulsd	%xmm8, %xmm6
	subsd	%xmm6, %xmm15
	divsd	%xmm13, %xmm15
	movsd	%xmm15, 232(%rsp)

	/* ------------- choose HLLE or HLLC --------------- */
	test	%r8, %r8
	jz	5f
	mov	(%rcx), %rax
	or	8(%rcx), %rax
	jnz	.Lhlle
5:
	/* ---------------- HLLC -------------------------- */
	xorpd	%xmm0, %xmm0
	movsd	248(%rsp), %xmm1		/* S_L */
	comisd	%xmm0, %xmm1
	jae	.LcopyFL			/* S_L >= 0 */
	movsd	264(%rsp), %xmm2		/* q* */
	comisd	%xmm0, %xmm2
	jae	.LstarL				/* q* >= 0 */
	movsd	256(%rsp), %xmm3		/* S_R */
	comisd	%xmm0, %xmm3
	jae	.LstarR				/* S_R >= 0 */
	jmp	.LcopyFR

.LstarL:
	xor	%eax, %eax
6:	movsd	160(%rsp,%rax), %xmm4
	subsd	0(%rsp,%rax), %xmm4
	mulsd	%xmm1, %xmm4
	addsd	40(%rsp,%rax), %xmm4
	movsd	%xmm4, (%r9,%rax)
	add	$8, %rax
	cmp	$40, %rax
	jne	6b
	jmp	.Lnext

.LstarR:
	xor	%eax, %eax
7:	movsd	200(%rsp,%rax), %xmm4
	subsd	80(%rsp,%rax), %xmm4
	mulsd	%xmm3, %xmm4
	addsd	120(%rsp,%rax), %xmm4
	movsd	%xmm4, (%r9,%rax)
	add	$8, %rax
	cmp	$40, %rax
	jne	7b
	jmp	.Lnext

.LcopyFL:
	movupd	40(%rsp), %xmm4
	movupd	%xmm4, 0(%r9)
	movupd	56(%rsp), %xmm4
	movupd	%xmm4, 16(%r9)
	movsd	72(%rsp), %xmm4
	movsd	%xmm4, 32(%r9)
	jmp	.Lnext

.LcopyFR:
	movupd	120(%rsp), %xmm4
	movupd	%xmm4, 0(%r9)
	movupd	136(%rsp), %xmm4
	movupd	%xmm4, 16(%r9)
	movsd	152(%rsp), %xmm4
	movsd	%xmm4, 32(%r9)
	jmp	.Lnext

	/* ---------------- HLLE -------------------------- */
.Lhlle:
	xorpd	%xmm0, %xmm0
	movsd	248(%rsp), %xmm1		/* S_L */
	comisd	%xmm0, %xmm1
	ja	.LcopyFL			/* S_L > 0 */
	movsd	256(%rsp), %xmm3		/* S_R */
	comisd	%xmm0, %xmm3
	jb	.LcopyFR			/* S_R < 0 */
	movapd	%xmm3, %xmm5
	subsd	%xmm1, %xmm5			/* S_R - S_L */
	movapd	%xmm3, %xmm6
	mulsd	%xmm1, %xmm6			/* S_R * S_L */
	xor	%eax, %eax
8:	movsd	40(%rsp,%rax), %xmm4		/* F_L */
	mulsd	%xmm3, %xmm4
	movsd	120(%rsp,%rax), %xmm7		/* F_R */
	mulsd	%xmm1, %xmm7
	subsd	%xmm7, %xmm4
	movsd	80(%rsp,%rax), %xmm7		/* U_R */
	subsd	0(%rsp,%rax), %xmm7		/* U_R - U_L */
	mulsd	%xmm6, %xmm7
	addsd	%xmm7, %xmm4
	divsd	%xmm5, %xmm4
	movsd	%xmm4, (%r9,%rax)
	add	$8, %rax
	cmp	$40, %rax
	jne	8b
	jmp	.Lnext

	/* ---------------- zero flux --------------------- */
.Lzero:
	xorpd	%xmm0, %xmm0
	movupd	%xmm0, 0(%r9)
	movupd	%xmm0, 16(%r9)
	movsd	%xmm0, 32(%r9)

.Lnext:
	add	$56, %r10
	add	$56, %r11
	add	$8, %rcx
	add	$40, %r9
	dec	%rdi
	jnz	.Lface

	mov	%rbp, %rsp
	pop	%rbp
	ret
	.size	spark_riemann, .-spark_riemann

	.section	.note.GNU-stack,"",@progbits
