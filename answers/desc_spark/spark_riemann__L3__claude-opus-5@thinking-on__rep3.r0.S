/* HLLC / HLLE Riemann solver, x86-64 System V, SSE2
 *
 * void spark_riemann(long n, const double *qm, const double *qp,
 *                    const long *shock, long hybrid, double tiny,
 *                    double *flux)
 *
 * rdi = n, rsi = qm, rdx = qp, rcx = shock, r8 = hybrid,
 * xmm0 = tiny, r9 = flux
 *
 * stack frame (rsp relative):
 *    40..72   UL[0..4]
 *    80..112  FL[0..4]
 *   120..152  UR[0..4]
 *   160..192  FR[0..4]
 *   200 rhoL  208 uL  216 pL
 *   224 rhoR  232 uR  240 pR
 */

	.section .rodata
	.align 8
.Lhalf:
	.double 0.5

	.text
	.globl	spark_riemann
	.type	spark_riemann, @function
spark_riemann:
	pushq	%rbx
	subq	$272, %rsp

	movapd	%xmm0, %xmm15		/* tiny */
	movq	%rdx, %r11		/* left  state ptr = qp + 56*f  */
	leaq	56(%rsi), %rsi		/* right state ptr = qm + 56*(f+1) */
	leaq	1(%rdi), %r10		/* number of faces = n+1 */

.Lloop:
	/* ---------------- threshold test ---------------- */
	movsd	(%r11), %xmm1		/* rhoL */
	movsd	32(%r11), %xmm5		/* pL   */
	comisd	%xmm15, %xmm1
	jb	.Lzero
	comisd	%xmm15, %xmm5
	jb	.Lzero
	movsd	(%rsi), %xmm0
	comisd	%xmm15, %xmm0
	jb	.Lzero
	movsd	32(%rsi), %xmm0
	comisd	%xmm15, %xmm0
	jb	.Lzero

	/* ---------------- left state ---------------- */
	movsd	8(%r11), %xmm2		/* uL */
	movsd	16(%r11), %xmm3		/* vL */
	movsd	24(%r11), %xmm4		/* wL */
	movsd	40(%r11), %xmm6		/* gL */
	movsd	48(%r11), %xmm7		/* eintL */

	mulsd	%xmm5, %xmm6
	divsd	%xmm1, %xmm6
	sqrtsd	%xmm6, %xmm8		/* aL */

	movapd	%xmm2, %xmm9
	mulsd	%xmm9, %xmm9
	movapd	%xmm3, %xmm0
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm9
	movapd	%xmm4, %xmm0
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9
	mulsd	.Lhalf(%rip), %xmm9
	addsd	%xmm7, %xmm9		/* EL */

	movsd	%xmm1, 40(%rsp)		/* UL0 */
	movapd	%xmm1, %xmm10
	mulsd	%xmm2, %xmm10		/* mL = rhoL*uL */
	movsd	%xmm10, 48(%rsp)	/* UL1 */
	movsd	%xmm10, 80(%rsp)	/* FL0 */
	movapd	%xmm1, %xmm0
	mulsd	%xmm3, %xmm0
	movsd	%xmm0, 56(%rsp)		/* UL2 */
	movapd	%xmm1, %xmm0
	mulsd	%xmm4, %xmm0
	movsd	%xmm0, 64(%rsp)		/* UL3 */
	movsd	%xmm9, 72(%rsp)		/* UL4 */
	movapd	%xmm10, %xmm0
	mulsd	%xmm2, %xmm0
	addsd	%xmm5, %xmm0
	movsd	%xmm0, 88(%rsp)		/* FL1 */
	movapd	%xmm10, %xmm0
	mulsd	%xmm3, %xmm0
	movsd	%xmm0, 96(%rsp)		/* FL2 */
	movapd	%xmm10, %xmm0
	mulsd	%xmm4, %xmm0
	movsd	%xmm0, 104(%rsp)	/* FL3 */
	movapd	%xmm9, %xmm0
	addsd	%xmm5, %xmm0
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, 112(%rsp)	/* FL4 */

	movsd	%xmm1, 200(%rsp)
	movsd	%xmm2, 208(%rsp)
	movsd	%xmm5, 216(%rsp)

	movapd	%xmm2, %xmm13
	subsd	%xmm8, %xmm13		/* SL = uL - aL */
	movapd	%xmm2, %xmm14
	addsd	%xmm8, %xmm14		/* SR = uL + aL */

	/* ---------------- right state ---------------- */
	movsd	(%rsi), %xmm1
	movsd	8(%rsi), %xmm2
	movsd	16(%rsi), %xmm3
	movsd	24(%rsi), %xmm4
	movsd	32(%rsi), %xmm5
	movsd	40(%rsi), %xmm6
	movsd	48(%rsi), %xmm7

	mulsd	%xmm5, %xmm6
	divsd	%xmm1, %xmm6
	sqrtsd	%xmm6, %xmm8		/* aR */

	movapd	%xmm2, %xmm9
	mulsd	%xmm9, %xmm9
	movapd	%xmm3, %xmm0
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm9
	movapd	%xmm4, %xmm0
	mulsd	%xmm0, %xmm0
	addsd	%xmm0, %xmm9
	mulsd	%xmm1, %xmm9
	mulsd	.Lhalf(%rip), %xmm9
	addsd	%xmm7, %xmm9		/* ER */

	movsd	%xmm1, 120(%rsp)	/* UR0 */
	movapd	%xmm1, %xmm10
	mulsd	%xmm2, %xmm10		/* mR */
	movsd	%xmm10, 128(%rsp)	/* UR1 */
	movsd	%xmm10, 160(%rsp)	/* FR0 */
	movapd	%xmm1, %xmm0
	mulsd	%xmm3, %xmm0
	movsd	%xmm0, 136(%rsp)	/* UR2 */
	movapd	%xmm1, %xmm0
	mulsd	%xmm4, %xmm0
	movsd	%xmm0, 144(%rsp)	/* UR3 */
	movsd	%xmm9, 152(%rsp)	/* UR4 */
	movapd	%xmm10, %xmm0
	mulsd	%xmm2, %xmm0
	addsd	%xmm5, %xmm0
	movsd	%xmm0, 168(%rsp)	/* FR1 */
	movapd	%xmm10, %xmm0
	mulsd	%xmm3, %xmm0
	movsd	%xmm0, 176(%rsp)	/* FR2 */
	movapd	%xmm10, %xmm0
	mulsd	%xmm4, %xmm0
	movsd	%xmm0, 184(%rsp)	/* FR3 */
	movapd	%xmm9, %xmm0
	addsd	%xmm5, %xmm0
	mulsd	%xmm2, %xmm0
	movsd	%xmm0, 192(%rsp)	/* FR4 */

	movsd	%xmm1, 224(%rsp)
	movsd	%xmm2, 232(%rsp)
	movsd	%xmm5, 240(%rsp)

	movapd	%xmm2, %xmm0
	subsd	%xmm8, %xmm0
	minsd	%xmm0, %xmm13		/* SL */
	movapd	%xmm2, %xmm0
	addsd	%xmm8, %xmm0
	maxsd	%xmm0, %xmm14		/* SR */

	/* ---------------- solver selection ---------------- */
	testq	%r8, %r8
	jz	.Lhllc
	movq	(%rcx), %rax
	orq	8(%rcx), %rax
	jz	.Lhllc

	/* ------------------- HLLE ------------------- */
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm13
	ja	.LcopyFL		/* SL > 0 */
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm14
	jb	.LcopyFR		/* SR < 0 */

	movapd	%xmm14, %xmm11
	subsd	%xmm13, %xmm11		/* SR - SL */
	movapd	%xmm14, %xmm12
	mulsd	%xmm13, %xmm12		/* SR * SL */
	xorl	%eax, %eax
.Lhlleloop:
	movsd	80(%rsp,%rax,8), %xmm0
	mulsd	%xmm14, %xmm0		/* SR*FL */
	movsd	160(%rsp,%rax,8), %xmm1
	mulsd	%xmm13, %xmm1		/* SL*FR */
	subsd	%xmm1, %xmm0
	movsd	120(%rsp,%rax,8), %xmm1
	subsd	40(%rsp,%rax,8), %xmm1	/* UR - UL */
	mulsd	%xmm12, %xmm1
	addsd	%xmm1, %xmm0
	divsd	%xmm11, %xmm0
	movsd	%xmm0, (%r9,%rax,8)
	incq	%rax
	cmpq	$5, %rax
	jb	.Lhlleloop
	jmp	.Lnext

	/* ------------------- HLLC ------------------- */
.Lhllc:
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm13
	jae	.LcopyFL		/* SL >= 0 */

	movsd	232(%rsp), %xmm1	/* uR */
	movapd	%xmm14, %xmm2
	subsd	%xmm1, %xmm2		/* SR - uR */
	movsd	224(%rsp), %xmm3
	mulsd	%xmm2, %xmm3		/* rhoR*(SR-uR) */
	movsd	128(%rsp), %xmm4
	mulsd	%xmm2, %xmm4		/* rhoR*uR*(SR-uR) */

	movsd	208(%rsp), %xmm6	/* uL */
	movapd	%xmm13, %xmm7
	subsd	%xmm6, %xmm7		/* SL - uL */
	movsd	200(%rsp), %xmm8
	mulsd	%xmm7, %xmm8		/* rhoL*(SL-uL) */
	movsd	48(%rsp), %xmm9
	mulsd	%xmm7, %xmm9		/* rhoL*uL*(SL-uL) */

	subsd	%xmm9, %xmm4
	addsd	216(%rsp), %xmm4
	subsd	240(%rsp), %xmm4	/* numerator */
	subsd	%xmm8, %xmm3		/* denominator */
	divsd	%xmm3, %xmm4
	movapd	%xmm4, %xmm10		/* qs */

	movapd	%xmm10, %xmm11
	subsd	%xmm6, %xmm11
	mulsd	%xmm8, %xmm11
	addsd	216(%rsp), %xmm11	/* ps */

	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm10
	jae	.Lleftstar		/* qs >= 0 */
	xorpd	%xmm0, %xmm0
	comisd	%xmm0, %xmm14
	jb	.LcopyFR		/* SR < 0 */
	movapd	%xmm14, %xmm12		/* S = SR */
	movl	$120, %ebx
	movsd	232(%rsp), %xmm6	/* u = uR */
	movsd	240(%rsp), %xmm7	/* p = pR */
	jmp	.Lstar
.Lleftstar:
	movapd	%xmm13, %xmm12		/* S = SL */
	movl	$40, %ebx
	movsd	216(%rsp), %xmm7	/* p = pL  (xmm6 already uL) */
.Lstar:
	movapd	%xmm12, %xmm0
	subsd	%xmm10, %xmm0		/* S - qs */
	movapd	%xmm12, %xmm1
	subsd	%xmm6, %xmm1
	divsd	%xmm0, %xmm1		/* r = (S-u)/(S-qs) */
	movapd	%xmm11, %xmm2
	mulsd	%xmm10, %xmm2		/* ps*qs */
	movapd	%xmm7, %xmm3
	mulsd	%xmm6, %xmm3		/* p*u */
	subsd	%xmm3, %xmm2
	divsd	%xmm0, %xmm2		/* (ps*qs - p*u)/(S-qs) */

	/* component 0 */
	movsd	(%rsp,%rbx), %xmm4
	mulsd	%xmm1, %xmm4		/* star0 = rho*r */
	movapd	%xmm4, %xmm5
	subsd	(%rsp,%rbx), %xmm5
	mulsd	%xmm12, %xmm5
	addsd	40(%rsp,%rbx), %xmm5
	movsd	%xmm5, (%r9)
	/* component 1 */
	movapd	%xmm4, %xmm5
	mulsd	%xmm10, %xmm5		/* star0*qs */
	subsd	8(%rsp,%rbx), %xmm5
	mulsd	%xmm12, %xmm5
	addsd	48(%rsp,%rbx), %xmm5
	movsd	%xmm5, 8(%r9)
	/* component 2 */
	movsd	16(%rsp,%rbx), %xmm5
	mulsd	%xmm1, %xmm5
	subsd	16(%rsp,%rbx), %xmm5
	mulsd	%xmm12, %xmm5
	addsd	56(%rsp,%rbx), %xmm5
	movsd	%xmm5, 16(%r9)
	/* component 3 */
	movsd	24(%rsp,%rbx), %xmm5
	mulsd	%xmm1, %xmm5
	subsd	24(%rsp,%rbx), %xmm5
	mulsd	%xmm12, %xmm5
	addsd	64(%rsp,%rbx), %xmm5
	movsd	%xmm5, 24(%r9)
	/* component 4 */
	movsd	32(%rsp,%rbx), %xmm5
	mulsd	%xmm1, %xmm5
	addsd	%xmm2, %xmm5
	subsd	32(%rsp,%rbx), %xmm5
	mulsd	%xmm12, %xmm5
	addsd	72(%rsp,%rbx), %xmm5
	movsd	%xmm5, 32(%r9)
	jmp	.Lnext

.LcopyFL:
	movsd	80(%rsp), %xmm0
	movsd	%xmm0, (%r9)
	movsd	88(%rsp), %xmm0
	movsd	%xmm0, 8(%r9)
	movsd	96(%rsp), %xmm0
	movsd	%xmm0, 16(%r9)
	movsd	104(%rsp), %xmm0
	movsd	%xmm0, 24(%r9)
	movsd	112(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext

.LcopyFR:
	movsd	160(%rsp), %xmm0
	movsd	%xmm0, (%r9)
	movsd	168(%rsp), %xmm0
	movsd	%xmm0, 8(%r9)
	movsd	176(%rsp), %xmm0
	movsd	%xmm0, 16(%r9)
	movsd	184(%rsp), %xmm0
	movsd	%xmm0, 24(%r9)
	movsd	192(%rsp), %xmm0
	movsd	%xmm0, 32(%r9)
	jmp	.Lnext

.Lzero:
	xorpd	%xmm0, %xmm0
	movsd	%xmm0, (%r9)
	movsd	%xmm0, 8(%r9)
	movsd	%xmm0, 16(%r9)
	movsd	%xmm0, 24(%r9)
	movsd	%xmm0, 32(%r9)

.Lnext:
	addq	$56, %r11
	addq	$56, %rsi
	addq	$8, %rcx
	addq	$40, %r9
	decq	%r10
	jnz	.Lloop

	addq	$272, %rsp
	popq	%rbx
	ret
	.size	spark_riemann, .-spark_riemann
	.section	.note.GNU-stack,"",@progbits
