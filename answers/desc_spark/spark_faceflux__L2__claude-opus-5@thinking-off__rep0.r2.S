/* spark_faceflux: x86-64 (SSE2/AVX/AVX2), AT&T syntax, System V ABI */

	.section	.rodata
	.align	32
.LCabs:		.quad	0x7fffffffffffffff
		.quad	0x7fffffffffffffff
.LCeta:		.double	1e-99
.LCe36:		.double	1e-36
.LCone:		.double	1.0
.LChalf:	.double	0.5
.LC085:		.double	0.85
.LC075:		.double	0.75
.LC010:		.double	0.10
.LC050:		.double	0.50
.LC1_3:		.double	0.33333333333333331483
.LC7_6:		.double	1.16666666666666674068
.LC11_6:	.double	1.83333333333333325932
.LC1_6:		.double	0.16666666666666665741
.LC5_6:		.double	0.83333333333333337034
.LC13_12:	.double	1.08333333333333325932
.LC1_4:		.double	0.25
.LC2:		.double	2.0
.LC3:		.double	3.0
.LC4:		.double	4.0
.LCgp:		.double	0.1
		.double	0.6
		.double	0.3
.LCgm:		.double	0.3
		.double	0.6
		.double	0.1

/* -------------------- stack frame map (rbp-relative) --------------------
   rbp-8 .. rbp-40 : pushed rbx, r12, r13, r14, r15.
   Data slots start at rbp-64.

   QPP  : Q+ of cell C-1  (left  face state V_L), 7 doubles
   QPC  : Q+ of cell C                          , 7 doubles
   QMC  : Q- of cell C    (right face state V_R), 7 doubles
   SL5  : left  face state scratch (floored copy), 7 doubles
   SR5  : right face state scratch (floored copy), 7 doubles
   ----------------------------------------------------------------------- */

#define QPP	-120
#define QPC	-176
#define QMC	-232
#define FLAT	-240
#define VN	-248
#define VQ	-256
#define VSH	-264
#define VHY	-272
#define VTI	-280
#define VSD	-288
#define VSP	-296
#define VCV	-304
#define VFL	-312
#define VC	-320
#define VCP	-328
#define FT	-360
#define UL	-400
#define UR	-440
#define FLX	-480
#define FRX	-520
#define USL	-560
#define USR	-600
#define VSL	-608
#define VSR	-616
#define VQS	-624
#define VPS	-632
#define VEL	-640
#define VER	-648
#define VCL	-656
#define VCR	-664
#define SLS	-728		/* floored left  state, 7 doubles */
#define SRS	-792		/* floored right state, 7 doubles */
#define FRES	-840		/* Riemann flux result, 5 doubles */
#define VNU	-848

	.text
	.globl	spark_faceflux
	.type	spark_faceflux, @function
spark_faceflux:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$1024, %rsp

	movq	%rdi, VN(%rbp)
	movq	%rsi, VQ(%rbp)
	movq	%rdx, VSH(%rbp)
	movq	%rcx, VHY(%rbp)
	vmovsd	%xmm0, VTI(%rbp)
	vmovsd	%xmm1, VSD(%rbp)
	vmovsd	%xmm2, VSP(%rbp)
	vmovsd	%xmm3, VCV(%rbp)
	movq	%r8, VFL(%rbp)

	movq	$-1, VC(%rbp)

/* ===================== loop over cells C = -1..n ===================== */
.Lcell:
	movq	VC(%rbp), %rax
	addq	$4, %rax
	imulq	$56, %rax, %rax
	addq	VQ(%rbp), %rax
	movq	%rax, VCP(%rbp)

/* --------------------------- flattening ------------------------------ */
	xorl	%ebx, %ebx
.Lft:
	movq	VCP(%rbp), %r12
	movq	%rbx, %rax
	imulq	$56, %rax, %rax
	leaq	-56(%r12,%rax), %r12		/* cell j = C-1+k */

	vmovsd	88(%r12), %xmm0			/* p_{j+1} */
	vsubsd	-24(%r12), %xmm0, %xmm0		/* - p_{j-1} */
	vandpd	.LCabs(%rip), %xmm0, %xmm0	/* dp_j */

	vmovsd	144(%r12), %xmm1		/* p_{j+2} */
	vsubsd	-80(%r12), %xmm1, %xmm1		/* - p_{j-2} */
	vandpd	.LCabs(%rip), %xmm1, %xmm1
	vmaxsd	.LCeta(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* b_j */

	vmovsd	40(%r12), %xmm3			/* gamma_j */
	vmulsd	32(%r12), %xmm3, %xmm3		/* gamma_j p_j */
	vdivsd	%xmm3, %xmm0, %xmm3		/* Z_j */

	/* a_j = max(0, min(1, (0.85 - b)/0.10)) */
	vmovsd	.LC085(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4
	vdivsd	.LC010(%rip), %xmm4, %xmm4
	vminsd	.LCone(%rip), %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4		/* a_j */

	/* cand = max(a, min(1, (0.75 - Z)/0.50)) */
	vmovsd	.LC075(%rip), %xmm6
	vsubsd	%xmm3, %xmm6, %xmm6
	vdivsd	.LC050(%rip), %xmm6, %xmm6
	vminsd	.LCone(%rip), %xmm6, %xmm6
	vmaxsd	%xmm4, %xmm6, %xmm6		/* candidate */

	vmovsd	64(%r12), %xmm1			/* u_{j+1} */
	vmovsd	-48(%r12), %xmm2		/* u_{j-1} */
	vcmpltsd %xmm2, %xmm1, %xmm3		/* u_{j+1} < u_{j-1} */
	vmovsd	.LCone(%rip), %xmm7
	vblendvpd %xmm3, %xmm6, %xmm7, %xmm6

	leaq	FT(%rbp), %rax
	vmovsd	%xmm6, (%rax,%rbx,8)
	incq	%rbx
	cmpq	$3, %rbx
	jl	.Lft

	leaq	FT(%rbp), %rax
	vmovsd	(%rax), %xmm0
	vminsd	8(%rax), %xmm0, %xmm0
	vminsd	16(%rax), %xmm0, %xmm0
	vmovsd	%xmm0, FLAT(%rbp)

/* ---------------- WENO reconstruction, 7 variables ------------------- */
	xorl	%ebx, %ebx
.Lvar:
	movq	VCP(%rbp), %r12
	leaq	(%r12,%rbx,8), %r12

	vmovsd	-112(%r12), %xmm10		/* a = q_{-2} */
	vmovsd	-56(%r12), %xmm11		/* b = q_{-1} */
	vmovsd	(%r12), %xmm12			/* c = q_0   */
	vmovsd	56(%r12), %xmm13		/* d = q_{+1} */
	vmovsd	112(%r12), %xmm14		/* e = q_{+2} */

	vmovsd	.LC2(%rip), %xmm15

	/* beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2 */
	vmulsd	%xmm15, %xmm11, %xmm0
	vsubsd	%xmm0, %xmm10, %xmm1
	vaddsd	%xmm12, %xmm1, %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	.LC13_12(%rip), %xmm1, %xmm1
	vmovsd	.LC4(%rip), %xmm2
	vmulsd	%xmm11, %xmm2, %xmm2
	vsubsd	%xmm2, %xmm10, %xmm3
	vmovsd	.LC3(%rip), %xmm2
	vmulsd	%xmm12, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vmulsd	.LC1_4(%rip), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1		/* beta1 */

	/* beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2 */
	vmulsd	%xmm15, %xmm12, %xmm0
	vsubsd	%xmm0, %xmm11, %xmm2
	vaddsd	%xmm13, %xmm2, %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vmulsd	.LC13_12(%rip), %xmm2, %xmm2
	vsubsd	%xmm13, %xmm11, %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vmulsd	.LC1_4(%rip), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2		/* beta2 */

	/* beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2 */
	vmulsd	%xmm15, %xmm13, %xmm0
	vsubsd	%xmm0, %xmm12, %xmm3
	vaddsd	%xmm14, %xmm3, %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vmulsd	.LC13_12(%rip), %xmm3, %xmm3
	vmovsd	.LC3(%rip), %xmm4
	vmulsd	%xmm12, %xmm4, %xmm4
	vmovsd	.LC4(%rip), %xmm5
	vmulsd	%xmm13, %xmm5, %xmm5
	vsubsd	%xmm5, %xmm4, %xmm4
	vaddsd	%xmm14, %xmm4, %xmm4
	vmulsd	%xmm4, %xmm4, %xmm4
	vmulsd	.LC1_4(%rip), %xmm4, %xmm4
	vaddsd	%xmm4, %xmm3, %xmm3		/* beta3 */

	/* tau5 = |beta1 - beta3| */
	vsubsd	%xmm3, %xmm1, %xmm0
	vandpd	.LCabs(%rip), %xmm0, %xmm0

	/* r_k = 1 + tau5/(beta_k + 1e-36) */
	vmovsd	.LCe36(%rip), %xmm4
	vmovsd	.LCone(%rip), %xmm5
	vaddsd	%xmm4, %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm1
	vaddsd	%xmm5, %xmm1, %xmm1		/* r1 */
	vaddsd	%xmm4, %xmm2, %xmm2
	vdivsd	%xmm2, %xmm0, %xmm2
	vaddsd	%xmm5, %xmm2, %xmm2		/* r2 */
	vaddsd	%xmm4, %xmm3, %xmm3
	vdivsd	%xmm3, %xmm0, %xmm3
	vaddsd	%xmm5, %xmm3, %xmm3		/* r3 */

	/* ------------------------ plus side ------------------------ */
	vmovsd	.LCgp(%rip), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	.LCgp+8(%rip), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	.LCgp+16(%rip), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm5, %xmm4, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7
	vdivsd	%xmm7, %xmm4, %xmm4		/* w1 */
	vdivsd	%xmm7, %xmm5, %xmm5		/* w2 */
	vdivsd	%xmm7, %xmm6, %xmm6		/* w3 */

	/* P1 = 1/3 a - 7/6 b + 11/6 c */
	vmovsd	.LC1_3(%rip), %xmm7
	vmulsd	%xmm10, %xmm7, %xmm7
	vmovsd	.LC7_6(%rip), %xmm8
	vmulsd	%xmm11, %xmm8, %xmm8
	vsubsd	%xmm8, %xmm7, %xmm7
	vmovsd	.LC11_6(%rip), %xmm8
	vmulsd	%xmm12, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm4, %xmm7, %xmm7
	/* P2 = -1/6 b + 5/6 c + 1/3 d */
	vmovsd	.LC5_6(%rip), %xmm8
	vmulsd	%xmm12, %xmm8, %xmm8
	vmovsd	.LC1_6(%rip), %xmm9
	vmulsd	%xmm11, %xmm9, %xmm9
	vsubsd	%xmm9, %xmm8, %xmm8
	vmovsd	.LC1_3(%rip), %xmm9
	vmulsd	%xmm13, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm5, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	/* P3 = 1/3 c + 5/6 d - 1/6 e */
	vmovsd	.LC1_3(%rip), %xmm8
	vmulsd	%xmm12, %xmm8, %xmm8
	vmovsd	.LC5_6(%rip), %xmm9
	vmulsd	%xmm13, %xmm9, %xmm9
	vaddsd	%xmm9, %xmm8, %xmm8
	vmovsd	.LC1_6(%rip), %xmm9
	vmulsd	%xmm14, %xmm9, %xmm9
	vsubsd	%xmm9, %xmm8, %xmm8
	vmulsd	%xmm6, %xmm8, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7		/* sum w^+_k P_k */

	vmovsd	FLAT(%rbp), %xmm9
	vsubsd	%xmm12, %xmm7, %xmm7
	vmulsd	%xmm9, %xmm7, %xmm7
	vaddsd	%xmm12, %xmm7, %xmm7		/* q+ */

	/* ------------------------ minus side ----------------------- */
	vmovsd	.LCgm(%rip), %xmm4
	vmulsd	%xmm1, %xmm4, %xmm4
	vmovsd	.LCgm+8(%rip), %xmm5
	vmulsd	%xmm2, %xmm5, %xmm5
	vmovsd	.LCgm+16(%rip), %xmm6
	vmulsd	%xmm3, %xmm6, %xmm6
	vaddsd	%xmm5, %xmm4, %xmm0
	vaddsd	%xmm6, %xmm0, %xmm0
	vdivsd	%xmm0, %xmm4, %xmm4
	vdivsd	%xmm0, %xmm5, %xmm5
	vdivsd	%xmm0, %xmm6, %xmm6

	/* M1 = -1/6 a + 5/6 b + 1/3 c */
	vmovsd	.LC5_6(%rip), %xmm0
	vmulsd	%xmm11, %xmm0, %xmm0
	vmovsd	.LC1_6(%rip), %xmm1
	vmulsd	%xmm10, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	vmovsd	.LC1_3(%rip), %xmm1
	vmulsd	%xmm12, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm4, %xmm0, %xmm0
	/* M2 = 1/3 b + 5/6 c - 1/6 d */
	vmovsd	.LC1_3(%rip), %xmm1
	vmulsd	%xmm11, %xmm1, %xmm1
	vmovsd	.LC5_6(%rip), %xmm2
	vmulsd	%xmm12, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	.LC1_6(%rip), %xmm2
	vmulsd	%xmm13, %xmm2, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm5, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	/* M3 = 11/6 c - 7/6 d + 1/3 e */
	vmovsd	.LC11_6(%rip), %xmm1
	vmulsd	%xmm12, %xmm1, %xmm1
	vmovsd	.LC7_6(%rip), %xmm2
	vmulsd	%xmm13, %xmm2, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vmovsd	.LC1_3(%rip), %xmm2
	vmulsd	%xmm14, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm6, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0		/* sum w^-_k M_k */

	vmovsd	FLAT(%rbp), %xmm9
	vsubsd	%xmm12, %xmm0, %xmm0
	vmulsd	%xmm9, %xmm0, %xmm0
	vaddsd	%xmm12, %xmm0, %xmm0		/* q- */

	/* monotonicity: if (q+ - q0)(q0 - q-) <= 0 -> both q0 */
	vsubsd	%xmm12, %xmm7, %xmm1
	vsubsd	%xmm0, %xmm12, %xmm2
	vmulsd	%xmm2, %xmm1, %xmm1
	vxorpd	%xmm3, %xmm3, %xmm3
	vcmplesd %xmm3, %xmm1, %xmm1
	vblendvpd %xmm1, %xmm12, %xmm7, %xmm7
	vblendvpd %xmm1, %xmm12, %xmm0, %xmm0

	leaq	QPC(%rbp), %rax
	vmovsd	%xmm7, (%rax,%rbx,8)
	leaq	QMC(%rbp), %rax
	vmovsd	%xmm0, (%rax,%rbx,8)

	incq	%rbx
	cmpq	$7, %rbx
	jl	.Lvar

/* ------------------- face f = C (only when C >= 0) ------------------- */
	movq	VC(%rbp), %rax
	testq	%rax, %rax
	js	.Lshift

	/* copy the two face states into scratch, then apply floors there,
	   so that QPP/QMC themselves are never modified. */
	leaq	QPP(%rbp), %rsi
	leaq	SLS(%rbp), %rdi
	movl	$7, %ecx
.Lcp1:
	vmovsd	(%rsi), %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rsi
	addq	$8, %rdi
	decl	%ecx
	jne	.Lcp1

	leaq	QMC(%rbp), %rsi
	leaq	SRS(%rbp), %rdi
	movl	$7, %ecx
.Lcp2:
	vmovsd	(%rsi), %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rsi
	addq	$8, %rdi
	decl	%ecx
	jne	.Lcp2

	leaq	SLS(%rbp), %r12			/* V_L */
	leaq	SRS(%rbp), %r13			/* V_R */

	/* floors: rho >= smalldens, p >= smallpres */
	vmovsd	VSD(%rbp), %xmm15
	vmovsd	(%r12), %xmm0
	vmaxsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r12)
	vmovsd	(%r13), %xmm0
	vmaxsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, (%r13)
	vmovsd	VSP(%rbp), %xmm15
	vmovsd	32(%r12), %xmm0
	vmaxsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, 32(%r12)
	vmovsd	32(%r13), %xmm0
	vmaxsd	%xmm15, %xmm0, %xmm0
	vmovsd	%xmm0, 32(%r13)

	/* Riemann result buffer defaults to zero */
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, FRES+0(%rbp)
	vmovsd	%xmm0, FRES+8(%rbp)
	vmovsd	%xmm0, FRES+16(%rbp)
	vmovsd	%xmm0, FRES+24(%rbp)
	vmovsd	%xmm0, FRES+32(%rbp)

	/* reject if 0 < rho < tiny or 0 < p < tiny on either side */
	vmovsd	VTI(%rbp), %xmm15
	vxorpd	%xmm14, %xmm14, %xmm14

	vmovsd	(%r12), %xmm0
	vcmpltsd %xmm15, %xmm0, %xmm1
	vcmpltsd %xmm0, %xmm14, %xmm2
	vandpd	%xmm2, %xmm1, %xmm1
	vmovmskpd %xmm1, %eax
	testl	$1, %eax
	jne	.Lvisc

	vmovsd	32(%r12), %xmm0
	vcmpltsd %xmm15, %xmm0, %xmm1
	vcmpltsd %xmm0, %xmm14, %xmm2
	vandpd	%xmm2, %xmm1, %xmm1
	vmovmskpd %xmm1, %eax
	testl	$1, %eax
	jne	.Lvisc

	vmovsd	(%r13), %xmm0
	vcmpltsd %xmm15, %xmm0, %xmm1
	vcmpltsd %xmm0, %xmm14, %xmm2
	vandpd	%xmm2, %xmm1, %xmm1
	vmovmskpd %xmm1, %eax
	testl	$1, %eax
	jne	.Lvisc

	vmovsd	32(%r13), %xmm0
	vcmpltsd %xmm15, %xmm0, %xmm1
	vcmpltsd %xmm0, %xmm14, %xmm2
	vandpd	%xmm2, %xmm1, %xmm1
	vmovmskpd %xmm1, %eax
	testl	$1, %eax
	jne	.Lvisc

/* ------- conserved states, physical fluxes, sound speeds ------- */
	/* ---- left ---- */
	vmovsd	(%r12), %xmm1			/* rho */
	vmovsd	8(%r12), %xmm2			/* u */
	vmovsd	16(%r12), %xmm3			/* v */
	vmovsd	24(%r12), %xmm4			/* w */
	vmovsd	32(%r12), %xmm5			/* p */
	vmovsd	48(%r12), %xmm6			/* eps */

	vmulsd	%xmm2, %xmm2, %xmm7
	vmulsd	%xmm3, %xmm3, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm4, %xmm4, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm1, %xmm7, %xmm7
	vmulsd	.LChalf(%rip), %xmm7, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7		/* E_L */
	vmovsd	%xmm7, VEL(%rbp)

	vmovsd	%xmm1, UL+0(%rbp)
	vmulsd	%xmm2, %xmm1, %xmm8		/* rho u */
	vmovsd	%xmm8, UL+8(%rbp)
	vmulsd	%xmm3, %xmm1, %xmm9
	vmovsd	%xmm9, UL+16(%rbp)
	vmulsd	%xmm4, %xmm1, %xmm9
	vmovsd	%xmm9, UL+24(%rbp)
	vmovsd	%xmm7, UL+32(%rbp)

	vmovsd	%xmm8, FLX+0(%rbp)
	vmulsd	%xmm2, %xmm8, %xmm9
	vaddsd	%xmm5, %xmm9, %xmm9
	vmovsd	%xmm9, FLX+8(%rbp)
	vmulsd	%xmm3, %xmm8, %xmm9
	vmovsd	%xmm9, FLX+16(%rbp)
	vmulsd	%xmm4, %xmm8, %xmm9
	vmovsd	%xmm9, FLX+24(%rbp)
	vaddsd	%xmm5, %xmm7, %xmm9
	vmulsd	%xmm2, %xmm9, %xmm9
	vmovsd	%xmm9, FLX+32(%rbp)

	vmovsd	40(%r12), %xmm9			/* gamma */
	vmulsd	%xmm5, %xmm9, %xmm9
	vdivsd	%xmm1, %xmm9, %xmm9
	vsqrtsd	%xmm9, %xmm9, %xmm9
	vmovsd	%xmm9, VCL(%rbp)

	/* ---- right ---- */
	vmovsd	(%r13), %xmm1
	vmovsd	8(%r13), %xmm2
	vmovsd	16(%r13), %xmm3
	vmovsd	24(%r13), %xmm4
	vmovsd	32(%r13), %xmm5
	vmovsd	48(%r13), %xmm6

	vmulsd	%xmm2, %xmm2, %xmm7
	vmulsd	%xmm3, %xmm3, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm4, %xmm4, %xmm8
	vaddsd	%xmm8, %xmm7, %xmm7
	vmulsd	%xmm1, %xmm7, %xmm7
	vmulsd	.LChalf(%rip), %xmm7, %xmm7
	vaddsd	%xmm6, %xmm7, %xmm7		/* E_R */
	vmovsd	%xmm7, VER(%rbp)

	vmovsd	%xmm1, UR+0(%rbp)
	vmulsd	%xmm2, %xmm1, %xmm8
	vmovsd	%xmm8, UR+8(%rbp)
	vmulsd	%xmm3, %xmm1, %xmm9
	vmovsd	%xmm9, UR+16(%rbp)
	vmulsd	%xmm4, %xmm1, %xmm9
	vmovsd	%xmm9, UR+24(%rbp)
	vmovsd	%xmm7, UR+32(%rbp)

	vmovsd	%xmm8, FRX+0(%rbp)
	vmulsd	%xmm2, %xmm8, %xmm9
	vaddsd	%xmm5, %xmm9, %xmm9
	vmovsd	%xmm9, FRX+8(%rbp)
	vmulsd	%xmm3, %xmm8, %xmm9
	vmovsd	%xmm9, FRX+16(%rbp)
	vmulsd	%xmm4, %xmm8, %xmm9
	vmovsd	%xmm9, FRX+24(%rbp)
	vaddsd	%xmm5, %xmm7, %xmm9
	vmulsd	%xmm2, %xmm9, %xmm9
	vmovsd	%xmm9, FRX+32(%rbp)

	vmovsd	40(%r13), %xmm9
	vmulsd	%xmm5, %xmm9, %xmm9
	vdivsd	%xmm1, %xmm9, %xmm9
	vsqrtsd	%xmm9, %xmm9, %xmm9
	vmovsd	%xmm9, VCR(%rbp)

	/* S_L = min(u_L - c_L, u_R - c_R), S_R = max(u_L + c_L, u_R + c_R) */
	vmovsd	8(%r12), %xmm0
	vmovsd	VCL(%rbp), %xmm1
	vmovsd	8(%r13), %xmm2
	vmovsd	VCR(%rbp), %xmm3
	vsubsd	%xmm1, %xmm0, %xmm4
	vsubsd	%xmm3, %xmm2, %xmm5
	vminsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, VSL(%rbp)
	vaddsd	%xmm1, %xmm0, %xmm4
	vaddsd	%xmm3, %xmm2, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, VSR(%rbp)

	/* hybrid + shock -> HLL */
	movq	VHY(%rbp), %rax
	testq	%rax, %rax
	je	.Lhllc
	movq	VC(%rbp), %rax
	movq	VSH(%rbp), %rcx
	cmpq	$0, (%rcx,%rax,8)		/* shock[f]  -> cell f-1 */
	jne	.Lhll
	cmpq	$0, 8(%rcx,%rax,8)		/* shock[f+1]-> cell f   */
	jne	.Lhll

/* ============================== HLLC ============================== */
.Lhllc:
	vmovsd	VSL(%rbp), %xmm0
	vsubsd	8(%r12), %xmm0, %xmm0		/* N_L */
	vmovsd	VSR(%rbp), %xmm1
	vsubsd	8(%r13), %xmm1, %xmm1		/* N_R */

	vmovsd	(%r13), %xmm2			/* rho_R */
	vmovsd	(%r12), %xmm4			/* rho_L */
	vmulsd	%xmm1, %xmm2, %xmm6		/* rho_R N_R */
	vmulsd	%xmm0, %xmm4, %xmm7		/* rho_L N_L */

	vmovsd	8(%r13), %xmm3
	vmulsd	%xmm6, %xmm3, %xmm3		/* rho_R N_R u_R */
	vmovsd	8(%r12), %xmm5
	vmulsd	%xmm7, %xmm5, %xmm5		/* rho_L N_L u_L */
	vsubsd	%xmm5, %xmm3, %xmm3
	vaddsd	32(%r12), %xmm3, %xmm3
	vsubsd	32(%r13), %xmm3, %xmm3
	vsubsd	%xmm7, %xmm6, %xmm8
	vdivsd	%xmm8, %xmm3, %xmm3		/* q* */
	vmovsd	%xmm3, VQS(%rbp)

	vmovsd	8(%r12), %xmm8
	vsubsd	%xmm8, %xmm3, %xmm8		/* q* - u_L */
	vmulsd	%xmm7, %xmm8, %xmm8
	vaddsd	32(%r12), %xmm8, %xmm8		/* p* */
	vmovsd	%xmm8, VPS(%rbp)

	vmovsd	VSL(%rbp), %xmm9
	vsubsd	%xmm3, %xmm9, %xmm9		/* D_L */
	vmovsd	VSR(%rbp), %xmm10
	vsubsd	%xmm3, %xmm10, %xmm10		/* D_R */

	/* U*_L */
	vdivsd	%xmm9, %xmm7, %xmm11		/* rho_L N_L / D_L */
	vmovsd	%xmm11, USL+0(%rbp)
	vmulsd	%xmm3, %xmm11, %xmm12
	vmovsd	%xmm12, USL+8(%rbp)
	vmovsd	16(%r12), %xmm12
	vmulsd	%xmm11, %xmm12, %xmm12
	vmovsd	%xmm12, USL+16(%rbp)
	vmovsd	24(%r12), %xmm12
	vmulsd	%xmm11, %xmm12, %xmm12
	vmovsd	%xmm12, USL+24(%rbp)
	vmovsd	VEL(%rbp), %xmm12
	vmulsd	%xmm0, %xmm12, %xmm12		/* E_L N_L */
	vmulsd	%xmm3, %xmm8, %xmm13		/* p* q* */
	vaddsd	%xmm13, %xmm12, %xmm12
	vmovsd	32(%r12), %xmm13
	vmulsd	8(%r12), %xmm13, %xmm13		/* p_L u_L */
	vsubsd	%xmm13, %xmm12, %xmm12
	vdivsd	%xmm9, %xmm12, %xmm12
	vmovsd	%xmm12, USL+32(%rbp)

	/* U*_R */
	vdivsd	%xmm10, %xmm6, %xmm11		/* rho_R N_R / D_R */
	vmovsd	%xmm11, USR+0(%rbp)
	vmulsd	%xmm3, %xmm11, %xmm12
	vmovsd	%xmm12, USR+8(%rbp)
	vmovsd	16(%r13), %xmm12
	vmulsd	%xmm11, %xmm12, %xmm12
	vmovsd	%xmm12, USR+16(%rbp)
	vmovsd	24(%r13), %xmm12
	vmulsd	%xmm11, %xmm12, %xmm12
	vmovsd	%xmm12, USR+24(%rbp)
	vmovsd	VER(%rbp), %xmm12
	vmulsd	%xmm1, %xmm12, %xmm12		/* E_R N_R */
	vmulsd	%xmm3, %xmm8, %xmm13
	vaddsd	%xmm13, %xmm12, %xmm12
	vmovsd	32(%r13), %xmm13
	vmulsd	8(%r13), %xmm13, %xmm13
	vsubsd	%xmm13, %xmm12, %xmm12
	vdivsd	%xmm10, %xmm12, %xmm12
	vmovsd	%xmm12, USR+32(%rbp)

	/* wave selection */
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	VSL(%rbp), %xmm1
	vcomisd	%xmm0, %xmm1
	jae	.Lcopy_FL			/* S_L >= 0 */

	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	VQS(%rbp), %xmm1
	vcomisd	%xmm0, %xmm1
	jb	.Lhllc_right			/* q* < 0 */

	xorl	%ebx, %ebx
	vmovsd	VSL(%rbp), %xmm3
.Lhllc_l:
	leaq	USL(%rbp), %rax
	vmovsd	(%rax,%rbx,8), %xmm0
	leaq	UL(%rbp), %rax
	vsubsd	(%rax,%rbx,8), %xmm0, %xmm0
	vmulsd	%xmm3, %xmm0, %xmm0
	leaq	FLX(%rbp), %rax
	vaddsd	(%rax,%rbx,8), %xmm0, %xmm0
	leaq	FRES(%rbp), %rax
	vmovsd	%xmm0, (%rax,%rbx,8)
	incq	%rbx
	cmpq	$5, %rbx
	jl	.Lhllc_l
	jmp	.Lvisc

.Lhllc_right:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	VSR(%rbp), %xmm1
	vcomisd	%xmm0, %xmm1
	jb	.Lcopy_FR			/* S_R < 0 */
	xorl	%ebx, %ebx
	vmovsd	VSR(%rbp), %xmm3
.Lhllc_r:
	leaq	USR(%rbp), %rax
	vmovsd	(%rax,%rbx,8), %xmm0
	leaq	UR(%rbp), %rax
	vsubsd	(%rax,%rbx,8), %xmm0, %xmm0
	vmulsd	%xmm3, %xmm0, %xmm0
	leaq	FRX(%rbp), %rax
	vaddsd	(%rax,%rbx,8), %xmm0, %xmm0
	leaq	FRES(%rbp), %rax
	vmovsd	%xmm0, (%rax,%rbx,8)
	incq	%rbx
	cmpq	$5, %rbx
	jl	.Lhllc_r
	jmp	.Lvisc

/* ======================= HLL (hybrid, shock) ======================= */
.Lhll:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	VSL(%rbp), %xmm1
	vcomisd	%xmm0, %xmm1
	ja	.Lcopy_FL			/* S_L > 0 */
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	VSR(%rbp), %xmm1
	vcomisd	%xmm0, %xmm1
	jb	.Lcopy_FR			/* S_R < 0 */

	vmovsd	VSL(%rbp), %xmm10
	vmovsd	VSR(%rbp), %xmm11
	vsubsd	%xmm10, %xmm11, %xmm12		/* S_R - S_L */
	vmulsd	%xmm10, %xmm11, %xmm13		/* S_R S_L */
	xorl	%ebx, %ebx
.Lhll_l:
	leaq	FLX(%rbp), %rax
	vmovsd	(%rax,%rbx,8), %xmm0
	vmulsd	%xmm11, %xmm0, %xmm0		/* S_R F_L */
	leaq	FRX(%rbp), %rax
	vmovsd	(%rax,%rbx,8), %xmm1
	vmulsd	%xmm10, %xmm1, %xmm1		/* S_L F_R */
	vsubsd	%xmm1, %xmm0, %xmm0
	leaq	UR(%rbp), %rax
	vmovsd	(%rax,%rbx,8), %xmm1
	leaq	UL(%rbp), %rax
	vsubsd	(%rax,%rbx,8), %xmm1, %xmm1
	vmulsd	%xmm13, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vdivsd	%xmm12, %xmm0, %xmm0
	leaq	FRES(%rbp), %rax
	vmovsd	%xmm0, (%rax,%rbx,8)
	incq	%rbx
	cmpq	$5, %rbx
	jl	.Lhll_l
	jmp	.Lvisc

.Lcopy_FL:
	xorl	%ebx, %ebx
.Lcfl:
	leaq	FLX(%rbp), %rax
	vmovsd	(%rax,%rbx,8), %xmm0
	leaq	FRES(%rbp), %rax
	vmovsd	%xmm0, (%rax,%rbx,8)
	incq	%rbx
	cmpq	$5, %rbx
	jl	.Lcfl
	jmp	.Lvisc

.Lcopy_FR:
	xorl	%ebx, %ebx
.Lcfr:
	leaq	FRX(%rbp), %rax
	vmovsd	(%rax,%rbx,8), %xmm0
	leaq	FRES(%rbp), %rax
	vmovsd	%xmm0, (%rax,%rbx,8)
	incq	%rbx
	cmpq	$5, %rbx
	jl	.Lcfr

/* ===================== artificial viscosity ====================== */
/* unreconstructed cells A = C-1, B = C;  W = (rho, rho u, E) applies to
   mass, x-momentum and energy; transverse momenta are unchanged.      */
.Lvisc:
	movq	VCP(%rbp), %r15			/* &cell C   (B) */
	leaq	-56(%r15), %r13			/* &cell C-1 (A) */

	movq	VC(%rbp), %rax
	imulq	$40, %rax, %rax
	addq	VFL(%rbp), %rax
	movq	%rax, %r14			/* &flux[5*f] */

	vmovsd	8(%r13), %xmm0
	vsubsd	8(%r15), %xmm0, %xmm0		/* u_A - u_B */
	vxorpd	%xmm1, %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	VCV(%rbp), %xmm0, %xmm0		/* nu */
	vmovsd	%xmm0, VNU(%rbp)

	/* mass */
	vmovsd	(%r13), %xmm1
	vsubsd	(%r15), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	FRES+0(%rbp), %xmm1, %xmm1
	vmovsd	%xmm1, 0(%r14)

	/* x-momentum */
	vmovsd	(%r13), %xmm1
	vmulsd	8(%r13), %xmm1, %xmm1
	vmovsd	(%r15), %xmm2
	vmulsd	8(%r15), %xmm2, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	FRES+8(%rbp), %xmm1, %xmm1
	vmovsd	%xmm1, 8(%r14)

	/* y- and z-momentum: Riemann flux only */
	vmovsd	FRES+16(%rbp), %xmm1
	vmovsd	%xmm1, 16(%r14)
	vmovsd	FRES+24(%rbp), %xmm1
	vmovsd	%xmm1, 24(%r14)

	/* energy */
	vmovsd	8(%r13), %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vmovsd	16(%r13), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmovsd	24(%r13), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm1, %xmm1
	vmulsd	(%r13), %xmm1, %xmm1
	vmulsd	.LChalf(%rip), %xmm1, %xmm1
	vaddsd	48(%r13), %xmm1, %xmm1		/* E^v_A */

	vmovsd	8(%r15), %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vmovsd	16(%r15), %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmovsd	24(%r15), %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	vmulsd	(%r15), %xmm2, %xmm2
	vmulsd	.LChalf(%rip), %xmm2, %xmm2
	vaddsd	48(%r15), %xmm2, %xmm2		/* E^v_B */

	vsubsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	FRES+32(%rbp), %xmm1, %xmm1
	vmovsd	%xmm1, 32(%r14)

/* ------------- carry Q+ of cell C into the "previous" slot ---------- */
.Lshift:
	leaq	QPC(%rbp), %rsi
	leaq	QPP(%rbp), %rdi
	movl	$7, %ecx
.Lsh:
	vmovsd	(%rsi), %xmm0
	vmovsd	%xmm0, (%rdi)
	addq	$8, %rsi
	addq	$8, %rdi
	decl	%ecx
	jne	.Lsh

	movq	VC(%rbp), %rax
	incq	%rax
	movq	%rax, VC(%rbp)
	cmpq	VN(%rbp), %rax
	jle	.Lcell

	addq	$1024, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux
	.section	.note.GNU-stack,"",@progbits
