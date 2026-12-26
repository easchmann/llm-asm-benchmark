/*
 *  void spark_riemann(long n, const double *qm, const double *qp,
 *                     const long *shock, long hybrid, double tiny,
 *                     double *flux);
 *
 *  System V register usage on entry:
 *      rdi  = n           rsi = qm        rdx = qp        rcx = shock
 *      r8   = hybrid      xmm0 = tiny     r9  = flux
 *
 *  Walking pointers kept in callee-saved registers:
 *      r14 = qm/qp base + 56*f            (state L of the face)
 *      r15 = qm base + 56*(f+1)           (state R of the face)
 *      r13 = shock base + 8*f
 *      r12 = flux base + 40*f
 *      rax = f
 *
 *  frame layout (rsp relative):
 *      0x00 SL   0x08 SR   0x10 qs   0x18 ps
 *      0x30 U_L[5]   0x58 F_L[5]
 *      0x80 U_R[5]   0xA8 F_R[5]
 */

	.text
	.p2align 4
	.globl	spark_riemann
	.type	spark_riemann,@function
spark_riemann:
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$0x100,%rsp

	movapd	%xmm0,%xmm15		/* xmm15 = tiny          */
	pxor	%xmm0,%xmm0		/* xmm0  = 0.0           */
	movq	%rdx,%r14		/* L state pointer       */
	leaq	56(%rsi),%r15		/* R state pointer       */
	movq	%rcx,%r13		/* shock pointer         */
	movq	%r9,%r12		/* flux pointer          */
	xorl	%eax,%eax		/* f = 0                 */

.Lloop:
	/* ---- kill the face when a primitive sits below the tiny floor ---- */
	movsd	0(%r14),%xmm1		/* rho_L */
	ucomisd	%xmm15,%xmm1
	jae	.Lt1
	ucomisd	%xmm0,%xmm1
	ja	.Lzero
.Lt1:
	movsd	0(%r15),%xmm1		/* rho_R */
	ucomisd	%xmm15,%xmm1
	jae	.Lt2
	ucomisd	%xmm0,%xmm1
	ja	.Lzero
.Lt2:
	movsd	32(%r14),%xmm1		/* p_L */
	ucomisd	%xmm15,%xmm1
	jae	.Lt3
	ucomisd	%xmm0,%xmm1
	ja	.Lzero
.Lt3:
	movsd	32(%r15),%xmm1		/* p_R */
	ucomisd	%xmm15,%xmm1
	jae	.Lwaves
	ucomisd	%xmm0,%xmm1
	ja	.Lzero

.Lwaves:
	/* ---- sound speeds and wave speeds ---- */
	movsd	40(%r14),%xmm1		/* gamma_L */
	mulsd	32(%r14),%xmm1
	divsd	0(%r14),%xmm1
	sqrtsd	%xmm1,%xmm1		/* c_L */

	movsd	40(%r15),%xmm2		/* gamma_R */
	mulsd	32(%r15),%xmm2
	divsd	0(%r15),%xmm2
	sqrtsd	%xmm2,%xmm2		/* c_R */

	movsd	8(%r14),%xmm3
	subsd	%xmm1,%xmm3		/* u_L - c_L */
	movsd	8(%r15),%xmm4
	subsd	%xmm2,%xmm4		/* u_R - c_R */
	minsd	%xmm4,%xmm3
	movsd	%xmm3,0x00(%rsp)	/* SL */

	movsd	8(%r14),%xmm3
	addsd	%xmm1,%xmm3		/* u_L + c_L */
	movsd	8(%r15),%xmm4
	addsd	%xmm2,%xmm4		/* u_R + c_R */
	maxsd	%xmm4,%xmm3
	movsd	%xmm3,0x08(%rsp)	/* SR */

	/* ---- left state: U_L @ 0x30, F_L @ 0x58 ---- */
	movsd	0(%r14),%xmm1		/* rho */
	movsd	8(%r14),%xmm2		/* u   */
	movsd	16(%r14),%xmm3		/* v   */
	movsd	24(%r14),%xmm4		/* w   */
	movsd	32(%r14),%xmm5		/* p   */
	movsd	48(%r14),%xmm7		/* re  */
	movapd	%xmm2,%xmm6
	mulsd	%xmm2,%xmm6
	movapd	%xmm3,%xmm8
	mulsd	%xmm3,%xmm8
	addsd	%xmm8,%xmm6
	movapd	%xmm4,%xmm8
	mulsd	%xmm4,%xmm8
	addsd	%xmm8,%xmm6		/* u^2+v^2+w^2 */
	mulsd	%xmm1,%xmm6
	mulsd	.Lhalf(%rip),%xmm6
	addsd	%xmm7,%xmm6		/* E */

	movsd	%xmm1,0x30(%rsp)	/* U0 = rho            */
	movapd	%xmm1,%xmm7
	mulsd	%xmm2,%xmm7		/* rho*u */
	movsd	%xmm7,0x38(%rsp)	/* U1 */
	movsd	%xmm7,0x58(%rsp)	/* F0 = rho*u          */
	movapd	%xmm1,%xmm8
	mulsd	%xmm3,%xmm8
	movsd	%xmm8,0x40(%rsp)	/* U2 = rho*v          */
	movapd	%xmm1,%xmm8
	mulsd	%xmm4,%xmm8
	movsd	%xmm8,0x48(%rsp)	/* U3 = rho*w          */
	movsd	%xmm6,0x50(%rsp)	/* U4 = E              */
	movapd	%xmm7,%xmm8
	mulsd	%xmm2,%xmm8
	addsd	%xmm5,%xmm8
	movsd	%xmm8,0x60(%rsp)	/* F1 = rho*u*u + p    */
	movapd	%xmm7,%xmm8
	mulsd	%xmm3,%xmm8
	movsd	%xmm8,0x68(%rsp)	/* F2 = rho*u*v        */
	movapd	%xmm7,%xmm8
	mulsd	%xmm4,%xmm8
	movsd	%xmm8,0x70(%rsp)	/* F3 = rho*u*w        */
	addsd	%xmm5,%xmm6		/* E + p */
	mulsd	%xmm2,%xmm6
	movsd	%xmm6,0x78(%rsp)	/* F4 = (E+p)*u        */

	/* ---- right state: U_R @ 0x80, F_R @ 0xA8 ---- */
	movsd	0(%r15),%xmm1
	movsd	8(%r15),%xmm2
	movsd	16(%r15),%xmm3
	movsd	24(%r15),%xmm4
	movsd	32(%r15),%xmm5
	movsd	48(%r15),%xmm7
	movapd	%xmm2,%xmm6
	mulsd	%xmm2,%xmm6
	movapd	%xmm3,%xmm8
	mulsd	%xmm3,%xmm8
	addsd	%xmm8,%xmm6
	movapd	%xmm4,%xmm8
	mulsd	%xmm4,%xmm8
	addsd	%xmm8,%xmm6
	mulsd	%xmm1,%xmm6
	mulsd	.Lhalf(%rip),%xmm6
	addsd	%xmm7,%xmm6		/* E */

	movsd	%xmm1,0x80(%rsp)
	movapd	%xmm1,%xmm7
	mulsd	%xmm2,%xmm7		/* rho*u */
	movsd	%xmm7,0x88(%rsp)
	movsd	%xmm7,0xA8(%rsp)	/* F0 */
	movapd	%xmm1,%xmm8
	mulsd	%xmm3,%xmm8
	movsd	%xmm8,0x90(%rsp)
	movapd	%xmm1,%xmm8
	mulsd	%xmm4,%xmm8
	movsd	%xmm8,0x98(%rsp)
	movsd	%xmm6,0xA0(%rsp)	/* E */
	movapd	%xmm7,%xmm8
	mulsd	%xmm2,%xmm8
	addsd	%xmm5,%xmm8
	movsd	%xmm8,0xB0(%rsp)	/* F1 */
	movapd	%xmm7,%xmm8
	mulsd	%xmm3,%xmm8
	movsd	%xmm8,0xB8(%rsp)	/* F2 */
	movapd	%xmm7,%xmm8
	mulsd	%xmm4,%xmm8
	movsd	%xmm8,0xC0(%rsp)	/* F3 */
	addsd	%xmm5,%xmm6
	mulsd	%xmm2,%xmm6
	movsd	%xmm6,0xC8(%rsp)	/* F4 */

	/* ---- HLLE if hybrid and either cell is flagged ---- */
	testq	%r8,%r8
	jz	.Lhllc
	cmpq	$0,(%r13)		/* shock[f]   : cell f-1 */
	jne	.Lhlle
	cmpq	$0,8(%r13)		/* shock[f+1] : cell f   */
	jne	.Lhlle

	/* ============================== HLLC ============================== */
.Lhllc:
	movsd	0x00(%rsp),%xmm1	/* SL */
	ucomisd	%xmm0,%xmm1
	jae	.LuseL			/* SL >= 0 -> F_L */

	movsd	0x08(%rsp),%xmm2	/* SR */
	movsd	8(%r15),%xmm3		/* u_R */
	movsd	8(%r14),%xmm4		/* u_L */
	movapd	%xmm2,%xmm5
	subsd	%xmm3,%xmm5		/* SR - u_R */
	movsd	0(%r15),%xmm6		/* rho_R */
	mulsd	%xmm5,%xmm6		/* A_R = rho_R (SR-u_R) */
	movapd	%xmm1,%xmm5
	subsd	%xmm4,%xmm5		/* SL - u_L */
	movsd	0(%r14),%xmm7		/* rho_L */
	mulsd	%xmm5,%xmm7		/* A_L = rho_L (SL-u_L) */

	movapd	%xmm6,%xmm8
	mulsd	%xmm3,%xmm8		/* A_R u_R */
	movapd	%xmm7,%xmm9
	mulsd	%xmm4,%xmm9		/* A_L u_L */
	subsd	%xmm9,%xmm8
	addsd	32(%r14),%xmm8		/* + p_L */
	subsd	32(%r15),%xmm8		/* - p_R */

	movapd	%xmm6,%xmm9
	subsd	%xmm7,%xmm9		/* A_R - A_L */
	divsd	%xmm9,%xmm8		/* qs */
	movsd	%xmm8,0x10(%rsp)

	movapd	%xmm8,%xmm9
	subsd	%xmm4,%xmm9		/* qs - u_L */
	mulsd	%xmm7,%xmm9		/* A_L (qs - u_L) */
	addsd	32(%r14),%xmm9		/* + p_L */
	movsd	%xmm9,0x18(%rsp)	/* ps */

	ucomisd	%xmm0,%xmm8		/* qs ? 0 */
	jae	.LstarL
	movsd	0x08(%rsp),%xmm1	/* SR */
	ucomisd	%xmm0,%xmm1
	jae	.LstarR
	jmp	.LuseR			/* SR < 0 -> F_R */

.LstarL:
	leaq	0x30(%rsp),%r11		/* &U_L */
	movq	%r14,%r10		/* state L */
	movsd	0x00(%rsp),%xmm1	/* S = SL */
	jmp	.LstarK
.LstarR:
	leaq	0x80(%rsp),%r11		/* &U_R */
	movq	%r15,%r10		/* state R */
	movsd	0x08(%rsp),%xmm1	/* S = SR */

.LstarK:
	movsd	0(%r10),%xmm2		/* rho_K */
	movsd	8(%r10),%xmm3		/* u_K */
	movsd	16(%r10),%xmm4		/* v_K */
	movsd	24(%r10),%xmm5		/* w_K */
	movsd	32(%r10),%xmm6		/* p_K */
	movsd	0x10(%rsp),%xmm7	/* qs */
	movsd	0x18(%rsp),%xmm8	/* ps */

	movapd	%xmm1,%xmm9
	subsd	%xmm7,%xmm9		/* d = S - qs */
	movapd	%xmm1,%xmm10
	subsd	%xmm3,%xmm10		/* S - u_K */
	movapd	%xmm2,%xmm11
	mulsd	%xmm10,%xmm11		/* rho_K (S-u_K) */
	divsd	%xmm9,%xmm11		/* rho_K (S-u_K)/d  */

	movapd	%xmm11,%xmm12		/* F0 */
	subsd	%xmm2,%xmm12
	mulsd	%xmm1,%xmm12
	addsd	0x28(%r11),%xmm12
	movsd	%xmm12,0x00(%r12)

	movapd	%xmm11,%xmm12		/* F1 */
	mulsd	%xmm7,%xmm12
	movapd	%xmm2,%xmm13
	mulsd	%xmm3,%xmm13
	subsd	%xmm13,%xmm12
	mulsd	%xmm1,%xmm12
	addsd	0x30(%r11),%xmm12
	movsd	%xmm12,0x08(%r12)

	movapd	%xmm11,%xmm12		/* F2 */
	subsd	%xmm2,%xmm12
	mulsd	%xmm4,%xmm12
	mulsd	%xmm1,%xmm12
	addsd	0x38(%r11),%xmm12
	movsd	%xmm12,0x10(%r12)

	movapd	%xmm11,%xmm12		/* F3 */
	subsd	%xmm2,%xmm12
	mulsd	%xmm5,%xmm12
	mulsd	%xmm1,%xmm12
	addsd	0x40(%r11),%xmm12
	movsd	%xmm12,0x18(%r12)

	movsd	0x20(%r11),%xmm12	/* F4 */
	mulsd	%xmm10,%xmm12		/* E_K (S-u_K) */
	movapd	%xmm8,%xmm13
	mulsd	%xmm7,%xmm13		/* ps qs */
	mulsd	%xmm3,%xmm6		/* p_K u_K */
	subsd	%xmm6,%xmm13
	addsd	%xmm12,%xmm13
	divsd	%xmm9,%xmm13		/* Us4 */
	subsd	0x20(%r11),%xmm13	/* Us4 - E_K */
	mulsd	%xmm1,%xmm13
	addsd	0x48(%r11),%xmm13	/* + F_K4 */
	movsd	%xmm13,0x20(%r12)
	jmp	.Ladvance

	/* ============================== HLLE ============================== */
.Lhlle:
	movsd	0x00(%rsp),%xmm1	/* SL */
	ucomisd	%xmm0,%xmm1
	ja	.LuseL			/* SL > 0 -> F_L */
	movsd	0x08(%rsp),%xmm2	/* SR */
	ucomisd	%xmm0,%xmm2
	jb	.LuseR			/* SR < 0 -> F_R */

	movsd	0x08(%rsp),%xmm1	/* SR */
	movsd	0x00(%rsp),%xmm2	/* SL */
	movapd	%xmm1,%xmm3
	subsd	%xmm2,%xmm3		/* SR - SL */
	movapd	%xmm1,%xmm4
	mulsd	%xmm2,%xmm4		/* SR * SL */

	leaq	0x30(%rsp),%rdx		/* &U_L[i] */
	leaq	0x80(%rsp),%rsi		/* &U_R[i] */
	leaq	0x58(%rsp),%rcx		/* &F_L[i] */
	leaq	0xA8(%rsp),%r9		/* &F_R[i] */
	movq	%r12,%r11		/* &flux[i] */
	movl	$5,%r10d
.Lhlle1:
	movapd	%xmm1,%xmm5
	mulsd	(%rcx),%xmm5		/* SR F_L */
	movapd	%xmm2,%xmm6
	mulsd	(%r9),%xmm6		/* SL F_R */
	subsd	%xmm6,%xmm5
	movsd	(%rsi),%xmm6
	subsd	(%rdx),%xmm6		/* U_R - U_L */
	mulsd	%xmm4,%xmm6
	addsd	%xmm6,%xmm5
	divsd	%xmm3,%xmm5
	movsd	%xmm5,(%r11)
	addq	$8,%rdx
	addq	$8,%rsi
	addq	$8,%rcx
	addq	$8,%r9
	addq	$8,%r11
	decq	%r10
	jnz	.Lhlle1
	jmp	.Ladvance

	/* ---- copy a one-sided flux ---- */
.LuseL:
	movupd	0x58(%rsp),%xmm1
	movupd	%xmm1,0x00(%r12)
	movupd	0x68(%rsp),%xmm1
	movupd	%xmm1,0x10(%r12)
	movsd	0x78(%rsp),%xmm1
	movsd	%xmm1,0x20(%r12)
	jmp	.Ladvance

.LuseR:
	movupd	0xA8(%rsp),%xmm1
	movupd	%xmm1,0x00(%r12)
	movupd	0xB8(%rsp),%xmm1
	movupd	%xmm1,0x10(%r12)
	movsd	0xC8(%rsp),%xmm1
	movsd	%xmm1,0x20(%r12)
	jmp	.Ladvance

	/* ---- dead face ---- */
.Lzero:
	movsd	%xmm0,0x00(%r12)
	movsd	%xmm0,0x08(%r12)
	movsd	%xmm0,0x10(%r12)
	movsd	%xmm0,0x18(%r12)
	movsd	%xmm0,0x20(%r12)

	/* ---- next face ---- */
.Ladvance:
	addq	$56,%r14
	addq	$56,%r15
	addq	$8,%r13
	addq	$40,%r12
	incq	%rax
	cmpq	%rdi,%rax
	jle	.Lloop

	addq	$0x100,%rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	ret
	.size	spark_riemann,.-spark_riemann

	.section	.rodata
	.align	8
.Lhalf:
	.double	0.5
