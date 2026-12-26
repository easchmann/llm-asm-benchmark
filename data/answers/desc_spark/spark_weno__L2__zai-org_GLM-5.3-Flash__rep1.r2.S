/*
 * spark_weno.S — WENO-Z (5th order) reconstruction of the primitive state,
 * applied separately to each of the 7 variables, for every cell i in [0,n).
 *
 * void spark_weno(long n, const double *q, const double *flat,
 *                 double smalldens, double smallpres,
 *                 double *qm, double *qp)
 *
 * Integer/pointer args : rdi=n, rsi=q, rdx=flat, rcx=qm, r8=qp
 * Floating point args  : xmm0=smalldens, xmm1=smallpres
 *
 * Cell i of q starts at element 7*(i+2).  The 7 doubles are processed as a
 * 4-lane chunk (vars 0..3) and a 3-lane chunk (vars 4..6).  For each chunk:
 * three parabolic candidates P1..P3 and M1..M3, smoothness indicators
 * beta1..beta3, tau5=|beta1-beta3|, WENO-Z weights with
 * (gam+)=.1,.6,.3 / (gam-)=.3,.6,.1, flatness blending with flat[i],
 * monotonicity reset (u+-q)*(q-u-)<=0 -> u+=u-=q, stores to qp/qm.
 * Then rho and p of cell i in qm/qp are clipped to smalldens/smallpres.
 */

	.text
	.globl	spark_weno
	.type	spark_weno, @function

/* Macro: reconstruct one chunk of 4 variables.
   \IS2 == 0 : variables 0..3, full-width unmasked loads/stores.
   \IS2 == 1 : variables 4..6; lane 3 dropped via vmaskmovpd (both for the
               final q_{+2} load, to avoid reading past the array, and for
               the stores). */

	.macro	WENOCHUNK IS2

	/* load q_{i-2}..q_{i+2} for this chunk (4 consecutive doubles each) */
.if \IS2
	vmovupd	  32(%rsi,%r10,8), %ymm0		/* q_{-2}, vars 4..7 */
	vmovupd	  88(%rsi,%r10,8), %ymm1		/* q_{-1} */
	vmovupd	 144(%rsi,%r10,8), %ymm2		/* q_0    */
	vmovupd	 200(%rsi,%r10,8), %ymm3		/* q_{+1} */
	vmovapd	KCTTF(%rip), %ymm7			/* lanes 0..2 valid */
	vmaskmovpd 256(%rsi,%r10,8), %ymm7, %ymm4	/* q_{+2} */
.else
	vmovupd	   (%rsi,%r10,8), %ymm0		/* q_{-2}, vars 0..3 */
	vmovupd	  56(%rsi,%r10,8), %ymm1		/* q_{-1} */
	vmovupd	 112(%rsi,%r10,8), %ymm2		/* q_0    */
	vmovupd	 168(%rsi,%r10,8), %ymm3		/* q_{+1} */
	vmovupd	 224(%rsi,%r10,8), %ymm4		/* q_{+2} */
.endif

	/* ---- beta1 = 13/12 d1^2 + 1/4 e1^2   (ymm9) ---- */
	/* d1 = q_{-2}-2q_{-1}+q_0 ; e1 = q_{-2}-4q_{-1}+3q_0 */
	vsubpd	%ymm1, %ymm0, %ymm5		/* q_{-2} - q_{-1} */
	vsubpd	%ymm1, %ymm5, %ymm5		/* - q_{-1}        */
	vaddpd	%ymm2, %ymm5, %ymm5		/* d1 = ... + q_0  */
	vaddpd	%ymm1, %ymm1, %ymm6		/* 2 q_{-1} */
	vaddpd	%ymm6, %ymm6, %ymm7		/* 4 q_{-1} */
	vsubpd	%ymm7, %ymm0, %ymm7		/* q_{-2} - 4 q_{-1} */
	vaddpd	%ymm2, %ymm2, %ymm6		/* 2 q_0 */
	vaddpd	%ymm2, %ymm6, %ymm6		/* 3 q_0 */
	vaddpd	%ymm6, %ymm7, %ymm6		/* e1 = q_{-2} - 4q_{-1} + 3q_0 */
	vmulpd	%ymm6, %ymm6, %ymm9
	vmulpd	KC14(%rip), %ymm9, %ymm9	/* 1/4 e1^2 */
	vmulpd	%ymm5, %ymm5, %ymm14
	vmulpd	KC1312(%rip), %ymm14, %ymm14	/* 13/12 d1^2 */
	vaddpd	%ymm9, %ymm14, %ymm9		/* beta1 */

	/* ---- beta2 = 13/12 d2^2 + 1/4 e2^2   (ymm10) ---- */
	/* d2 = q_{-1}-2q_0+q_{+1} ; e2 = q_{-1}-q_{+1} */
	vsubpd	%ymm2, %ymm1, %ymm5		/* a = q_{-1} - q_0 */
	vsubpd	%ymm2, %ymm3, %ymm6		/* b = q_{+1} - q_0 */
	vaddpd	%ymm6, %ymm5, %ymm7		/* d2 = a + b */
	vsubpd	%ymm6, %ymm5, %ymm5		/* e2 = a - b */
	vmulpd	%ymm5, %ymm5, %ymm10
	vmulpd	KC14(%rip), %ymm10, %ymm10	/* 1/4 e2^2 */
	vmulpd	%ymm7, %ymm7, %ymm14
	vmulpd	KC1312(%rip), %ymm14, %ymm14	/* 13/12 d2^2 */
	vaddpd	%ymm10, %ymm14, %ymm10		/* beta2 */

	/* ---- beta3 = 13/12 d3^2 + 1/4 e3^2   (ymm11) ---- */
	/* d3 = q_0-2q_{+1}+q_{+2} ; e3 = 3q_0-4q_{+1}+q_{+2} */
	vsubpd	%ymm3, %ymm4, %ymm5		/* c = q_{+2} - q_{+1} */
	vsubpd	%ymm3, %ymm2, %ymm6		/* d = q_0 - q_{+1} */
	vaddpd	%ymm6, %ymm5, %ymm7		/* d3 = d + c */
	vaddpd	%ymm6, %ymm6, %ymm8		/* 2 d */
	vaddpd	%ymm7, %ymm8, %ymm8		/* e3 = 3d + c = 3q_0-4q_{+1}+q_{+2} */
	vmulpd	%ymm8, %ymm8, %ymm11
	vmulpd	KC14(%rip), %ymm11, %ymm11	/* 1/4 e3^2 */
	vmulpd	%ymm7, %ymm7, %ymm14
	vmulpd	KC1312(%rip), %ymm14, %ymm14	/* 13/12 d3^2 */
	vaddpd	%ymm11, %ymm14, %ymm11		/* beta3 */

	/* ---- tau5 = |beta1 - beta3| ---- */
	vsubpd	%ymm11, %ymm9, %ymm12
	vandpd	KCABS(%rip), %ymm12, %ymm12	/* tau5 */

	vmovsd	(%rdx), %xmm15
	vbroadcastsd %xmm15, %ymm15		/* f = flat[i] */

	/* ============ right face (u+), gam+ = (0.1, 0.6, 0.3) ============ */
	vxorpd	%ymm7, %ymm7, %ymm7		/* acc = sum alpha_k P_k */
	vxorpd	%ymm8, %ymm8, %ymm8		/* S   = sum alpha_k     */

	/* k = 1 :  P1 = 1/3 q_{-2} - 7/6 q_{-1} + 11/6 q_0 */
	vmulpd	KC116(%rip), %ymm2, %ymm5
	vmulpd	KCm76(%rip), %ymm1, %ymm14
	vaddpd	%ymm14, %ymm5, %ymm5
	vmulpd	KC13RD(%rip), %ymm0, %ymm14
	vaddpd	%ymm14, %ymm5, %ymm5		/* P1 */
	vaddpd	KCEPS(%rip), %ymm9, %ymm6
	vdivpd	%ymm6, %ymm12, %ymm6		/* tau/(beta1+eps) */
	vaddpd	KCONE(%rip), %ymm6, %ymm6
	vmulpd	KR1(%rip), %ymm6, %ymm6		/* alpha1+ = 0.1*(1+..) */
	vmulpd	%ymm6, %ymm5, %ymm14
	vaddpd	%ymm14, %ymm7, %ymm7
	vaddpd	%ymm6, %ymm8, %ymm8

	/* k = 2 :  P2 = -1/6 q_{-1} + 5/6 q_0 + 1/3 q_{+1} */
	vmulpd	KC56(%rip), %ymm2, %ymm5
	vmulpd	KCm16(%rip), %ymm1, %ymm14
	vaddpd	%ymm14, %ymm5, %ymm5
	vmulpd	KC13RD(%rip), %ymm3, %ymm14
	vaddpd	%ymm14, %ymm5, %ymm5		/* P2 */
	vaddpd	KCEPS(%rip), %ymm10, %ymm6
	vdivpd	%ymm6, %ymm12, %ymm6		/* tau/(beta2+eps) */
	vaddpd	KCONE(%rip), %ymm6, %ymm6
	vmulpd	KR2(%rip), %ymm6, %ymm6		/* alpha2+ = 0.6*(1+..) */
	vmulpd	%ymm6, %ymm5, %ymm14
	vaddpd	%ymm14, %ymm7, %ymm7
	vaddpd	%ymm6, %ymm8, %ymm8

	/* k = 3 :  P3 = 1/3 q_0 + 5/6 q_{+1} - 1/6 q_{+2} */
	vmulpd	KC56(%rip), %ymm3, %ymm5
	vmulpd	KCm16(%rip), %ymm4, %ymm14
	vaddpd	%ymm14, %ymm5, %ymm5
	vmulpd	KC13RD(%rip), %ymm2, %ymm14
	vaddpd	%ymm14, %ymm5, %ymm5		/* P3 */
	vaddpd	KCEPS(%rip), %ymm11, %ymm6
	vdivpd	%ymm6, %ymm12, %ymm6		/* tau/(beta3+eps) */
	vaddpd	KCONE(%rip), %ymm6, %ymm6
	vmulpd	KR3(%rip), %ymm6, %ymm6		/* alpha3+ = 0.3*(1+..) */
	vmulpd	%ymm6, %ymm5, %ymm14
	vaddpd	%ymm14, %ymm7, %ymm7
	vaddpd	%ymm6, %ymm8, %ymm8

	/* u+ = f * (acc/S) + (1-f) q_0 */
	vdivpd	%ymm8, %ymm7, %ymm5
	vmovapd	KCONE(%rip), %ymm6
	vsubpd	%ymm15, %ymm6, %ymm6		/* 1 - f */
	vmulpd	%ymm2, %ymm6, %ymm6		/* (1-f) q_0 */
	vmulpd	%ymm15, %ymm5, %ymm14		/* f * W+ */
	vaddpd	%ymm14, %ymm6, %ymm6
	vmovapd	%ymm6, %ymm13			/* stash u+ */

	/* ============ left face (u-), gam- = (0.3, 0.6, 0.1) ============ */
	vxorpd	%ymm7, %ymm7, %ymm7		/* acc = sum alpha_k M_k */
	vxorpd	%ymm8, %ymm8, %ymm8		/* S   = sum alpha_k     */

	/* k = 1 :  M1 = -1/6 q_{-2} + 5/6 q_{-1} + 1/3 q_0 */
	vmulpd	KC13RD(%rip), %ymm2, %ymm5
	vmulpd	KC56(%rip), %ymm1, %ymm14
	vaddpd	%ymm14, %ymm5, %ymm5
	vmulpd	KCm16(%rip), %ymm0, %ymm14
	vaddpd	%ymm14, %ymm5, %ymm5		/* M1 */
	vaddpd	KCEPS(%rip), %ymm9, %ymm6
	vdivpd	%ymm6, %ymm12, %ymm6		/* tau/(beta1+eps) */
	vaddpd	KCONE(%rip), %ymm6, %ymm6
	vmulpd	KR3(%rip), %ymm6, %ymm6		/* alpha1- = 0.3*(1+..) */
	vmulpd	%ymm6, %ymm5, %ymm14
	vaddpd	%ymm14, %ymm7, %ymm7
	vaddpd	%ymm6, %ymm8, %ymm8

	/* k = 2 :  M2 = 1/3 q_{-1} + 5/6 q_0 - 1/6 q_{+1} */
	vmulpd	KC56(%rip), %ymm2, %ymm5
	vmulpd	KC13RD(%rip), %ymm1, %ymm14
	vaddpd	%ymm14, %ymm5, %ymm5
	vmulpd	KCm16(%rip), %ymm3, %ymm14
	vaddpd	%ymm14, %ymm5, %ymm5		/* M2 */
	vaddpd	KCEPS(%rip), %ymm10, %ymm6
	vdivpd	%ymm6, %ymm12, %ymm6		/* tau/(beta2+eps) */
	vaddpd	KCONE(%rip), %ymm6, %ymm6
	vmulpd	KR2(%rip), %ymm6, %ymm6		/* alpha2- = 0.6*(1+..) */
	vmulpd	%ymm6, %ymm5, %ymm14
	vaddpd	%ymm14, %ymm7, %ymm7
	vaddpd	%ymm6, %ymm8, %ymm8

	/* k = 3 :  M3 = 11/6 q_0 - 7/6 q_{+1} + 1/3 q_{+2} */
	vmulpd	KC116(%rip), %ymm2, %ymm5
	vmulpd	KCm76(%rip), %ymm3, %ymm14
	vaddpd	%ymm14, %ymm5, %ymm5
	vmulpd	KC13RD(%rip), %ymm4, %ymm14
	vaddpd	%ymm14, %ymm5, %ymm5		/* M3 */
	vaddpd	KCEPS(%rip), %ymm11, %ymm6
	vdivpd	%ymm6, %ymm12, %ymm6		/* tau/(beta3+eps) */
	vaddpd	KCONE(%rip), %ymm6, %ymm6
	vmulpd	KR1(%rip), %ymm6, %ymm6		/* alpha3- = 0.1*(1+..) */
	vmulpd	%ymm6, %ymm5, %ymm14
	vaddpd	%ymm14, %ymm7, %ymm7
	vaddpd	%ymm6, %ymm8, %ymm8

	/* u- = f * (acc/S) + (1-f) q_0 */
	vdivpd	%ymm8, %ymm7, %ymm5
	vmovapd	KCONE(%rip), %ymm6
	vsubpd	%ymm15, %ymm6, %ymm6		/* 1 - f */
	vmulpd	%ymm2, %ymm6, %ymm6		/* (1-f) q_0 */
	vmulpd	%ymm15, %ymm5, %ymm14		/* f * W- */
	vaddpd	%ymm14, %ymm6, %ymm6		/* u- */

	/* ---- monotonicity check: (u+-q)(q-u-) <= 0 -> u+ = u- = q ---- */
	vsubpd	%ymm2, %ymm13, %ymm5		/* u+ - q_0 */
	vsubpd	%ymm6, %ymm2, %ymm7		/* q_0 - u- */
	vmulpd	%ymm7, %ymm5, %ymm5		/* t */
	vcmppd	$0x12, KCZERO(%rip), %ymm5, %ymm5 /* all-ones where t <= +0.0 */
	vblendvpd %ymm5, %ymm2, %ymm13, %ymm13	/* u+ <- q_0 where t <= 0 */
	vblendvpd %ymm5, %ymm2, %ymm6, %ymm6	/* u- <- q_0 where t <= 0 */

	/* ---- store into qp (u+) and qm (u-) ---- */
.if \IS2
	vmovapd	KCTTF(%rip), %ymm9		/* lanes 0..2 valid */
	vmaskmovpd %ymm13, %ymm9, 32(%r8)	/* qp: vars 4,5,6 */
	vmaskmovpd %ymm6,  %ymm9, 32(%rcx)	/* qm: vars 4,5,6 */
.else
	vmovupd	%ymm13, (%r8)			/* qp: vars 0..3 */
	vmovupd	%ymm6,  (%rcx)			/* qm: vars 0..3 */
.endif
	.endm

spark_weno:
	push	%r12				/* callee-saved, holds smallpres bits */
	movq	%xmm0, %r11			/* bit pattern of smalldens */
	movq	%xmm1, %r12			/* bit pattern of smallpres */
	mov	%rdi, %r9			/* r9 = remaining cells */
	xorl	%r10d, %r10d			/* r10 = 7*i (element offset) */
	test	%r9, %r9
	je	.Ldone

.Lloop:
	WENOCHUNK 0				/* variables 0..3 */
	WENOCHUNK 1				/* variables 4..6 */

	/* clip rho (var 0) and p (var 4) in both qm and qp of this cell */
	movq	%r11, %xmm0
	movsd	(%rcx), %xmm2
	vmaxsd	%xmm0, %xmm2, %xmm2
	movsd	%xmm2, (%rcx)			/* qm rho   <- max(rho, smalldens) */
	movq	%r12, %xmm1
	movsd	32(%rcx), %xmm2
	vmaxsd	%xmm1, %xmm2, %xmm2
	movsd	%xmm2, 32(%rcx)			/* qm p     <- max(p, smallpres)  */
	movq	%r11, %xmm0
	movsd	(%r8), %xmm2
	vmaxsd	%xmm0, %xmm2, %xmm2
	movsd	%xmm2, (%r8)			/* qp rho   <- max(rho, smalldens) */
	movq	%r12, %xmm1
	movsd	32(%r8), %xmm2
	vmaxsd	%xmm1, %xmm2, %xmm2
	movsd	%xmm2, 32(%r8)			/* qp p     <- max(p, smallpres)  */

	addq	$56, %rcx			/* next qm cell  (7 doubles) */
	addq	$56, %r8			/* next qp cell  (7 doubles) */
	addq	$7, %r10			/* next stencil element offset */
	addq	$8, %rdx			/* next flat[i] */
	dec	%r9
	jne	.Lloop

.Ldone:
	vzeroupper
	pop	%r12
	ret

	.size	spark_weno, .-spark_weno

/* 32-byte replicated double constants */
	.section .rodata
	.align 32
KC1312:	.double	1.0833333333333333, 1.0833333333333333
	.double	1.0833333333333333, 1.0833333333333333	/* 13/12 */

	.align 32
KC14:	.double	0.25, 0.25, 0.25, 0.25			/* 1/4 */

	.align 32
KC13RD:	.double	0.3333333333333333, 0.3333333333333333
	.double	0.3333333333333333, 0.3333333333333333	/* 1/3 */

	.align 32
KCm76:	.double	-1.1666666666666667, -1.1666666666666667
	.double	-1.1666666666666667, -1.1666666666666667	/* -7/6 */

	.align 32
KC116:	.double	1.8333333333333333, 1.8333333333333333
	.double	1.8333333333333333, 1.8333333333333333	/* 11/6 */

	.align 32
KC56:	.double	0.8333333333333334, 0.8333333333333334
	.double	0.8333333333333334, 0.8333333333333334	/* 5/6 */

	.align 32
KCm16:	.double	-0.16666666666666666, -0.16666666666666666
	.double	-0.16666666666666666, -0.16666666666666666 /* -1/6 */

	.align 32
KCONE:	.double	1.0, 1.0, 1.0, 1.0

	.align 32
KCZERO:	.double	0.0, 0.0, 0.0, 0.0

	.align 32
KCEPS:	.double	1.0e-36, 1.0e-36, 1.0e-36, 1.0e-36

	.align 32
KR1:	.double	0.1, 0.1, 0.1, 0.1			/* gam+_1 = gam-_3 */

	.align 32
KR2:	.double	0.6, 0.6, 0.6, 0.6			/* gam+_2 = gam-_2 */

	.align 32
KR3:	.double	0.3, 0.3, 0.3, 0.3			/* gam+_3 = gam-_1 */

	.align 32
KCABS:	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
	.quad	0x7fffffffffffffff, 0x7fffffffffffffff	/* |x| mask */

	.align 32
KCTTF:	.quad	0xffffffffffffffff, 0xffffffffffffffff
	.quad	0xffffffffffffffff, 0x0000000000000000	/* lane3 off */

	.section .note.GNU-stack,"",@progbits
