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
.LC025:		.double	0.25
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

/* ---------------- stack frame map (rbp-relative) ----------------
   NOTE: rbp-8 .. rbp-40 hold the pushed callee-saved registers
   (rbx, r12, r13, r14, r15), so every data slot starts at rbp-64.

   -120 ..  -64 : QPP[7]  Q+ of cell C-1      (left face state)
   -176 .. -120 : QPC[7]  Q+ of cell C
   -232 .. -176 : QMC[7]  Q- of cell C        (right face state)
   -240        : flat (f_C)
   -248        : n
   -256        : q
   -264        : shock
   -272        : hybrid
   -280        : tiny
   -288        : smalldens
   -296        : smallpres
   -304        : cvisc
   -312        : flux
   -320        : C (current cell index)
   -328        : cellptr = &q[7*(C+4)]
   -352 .. -336 : ftilde[3]
   -392 .. -360 : UL[5]
   -432 .. -400 : UR[5]
   -472 .. -440 : FL[5]
   -512 .. -480 : FR[5]
   -552 .. -520 : USL[5]
   -592 .. -560 : USR[5]
   -600        : S_L
   -608        : S_R
   -616        : qstar
   -624        : pstar
   -632        : E_L
   -640        : E_R
   -648        : c_L
   -656        : c_R
   ---------------------------------------------------------------- */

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
#define FT	-352
#define UL	-392
#define UR	-432
#define FL	-472
#define FR	-512
#define USL	-552
#define USR	-592
#define VSL	-600
#define VSR	-608
#define VQS	-616
#define VPS	-624
#define VEL	-632
#define VER	-640
#define VCL	-648
#define VCR	-656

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
	subq	$768, %rsp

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

/* ===================== loop over cells C = -1..n ================== */
.Lcell:
	movq	VC(%rbp), %rax
	addq	$4, %rax
	imulq	$56, %rax, %rax
	addq	VQ(%rbp), %rax
	movq	%rax, VCP(%rbp)

/* ------------------------- flattening ---------------------------- */
	xorl	%ebx, %ebx
.Lft:
	movq	VCP(%rbp), %r12
	movq	%rbx, %rax
	imulq	$56, %rax, %rax
	leaq	-56(%r12,%rax), %r12		/* cell j = C-1+k */

	vmovsd	88(%r12), %xmm0			/* p_{j+1} */
	vsubsd	-24(%r12), %xmm0, %xmm0		/* - p_{j-1} */
	vandpd	.LCabs(%rip), %xmm0, %xmm0	/* dp */

	vmovsd	144(%r12), %xmm1		/* p_{j+2} */
	vsubsd	-80(%r12), %xmm1, %xmm1		/* - p_{j-2} */
	vandpd	.LCabs(%rip), %xmm1, %xmm1
	vmaxsd	.LCeta(%rip), %xmm1, %xmm1
	vdivsd	%xmm1, %xmm0, %xmm2		/* b_j */

	vmovsd	40(%r12), %xmm3			/* gamma_j */
	vmulsd	32(%r12), %xmm3, %xmm3		/* gamma*p */
	vdivsd	%xmm3, %xmm0, %xmm3		/* Z_j */

	vmovsd	.LC085(%rip), %xmm4
	vsubsd	%xmm2, %xmm4, %xmm4		/* 0.85 - b */
	vmovsd	.LC085(%rip), %xmm5
	vsubsd	.LC075(%rip), %xmm5, %xmm5	/* 0.85 - 0.75 */
	vdivsd	%xmm5, %xmm4, %xmm4
	vminsd	.LCone(%rip), %xmm4, %xmm4
	vxorpd	%xmm5, %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4		/* a_j */

	vmovsd	.LC075(%rip), %xmm6
	vsubsd	%xmm3, %xmm6, %xmm6		/* 0.75 - Z */
	vmovsd	.LC075(%rip), %xmm7
	vsubsd	.LC025(%rip), %xmm7, %xmm7	/* 0.75 - 0.25 */
	vdivsd	%xmm7, %xmm6, %xmm6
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

/* ------------- WENO reconstruction for the 7 variables ----------- */
	xorl	%ebx, %ebx
.Lvar:
	movq	VCP(%rbp), %r12
	leaq	(%r12,%rbx,8), %r12

	vmovsd	-112(%r12), %xmm10		/* q_{-2} */
	vmovsd	-56(%r12), %xmm11		/* q_{-1} */
	vmovsd	(%r12), %xmm12			/* q_0   */
	vmovsd	56(%r12), %xmm13		/* q_{+1} */
	vmovsd	112(%r12), %xmm14		/* q_{+2} */

	vmovsd	.LC2(%rip), %xmm15

	/* beta1 = 13/12 (a-2b+c)^2 + 1/4 (a-4b+3c)^2 */
	vmulsd	%xmm15, %xmm11, %xmm0
	vmovapd	%xmm10, %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vaddsd	%xmm12, %xmm1, %xmm1
	vmulsd	%xmm1, %xmm1, %xmm1
	vmulsd	.LC13_12(%rip), %xmm1, %xmm1
	vmovsd	.LC4(%rip), %xmm2
	vmulsd	%xmm11, %xmm2, %xmm2
	vmovapd	%xmm10, %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vmovsd	.LC3(%rip), %xmm2
	vmulsd	%xmm12, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm3, %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vmulsd	.LC1_4(%rip), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm1, %xmm1		/* beta1 */

	/* beta2 = 13/12 (b-2c+d)^2 + 1/4 (b-d)^2 */
	vmulsd	%xmm15, %xmm12, %xmm0
	vmovapd	%xmm11, %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2
	vaddsd	%xmm13, %xmm2, %xmm2
	vmulsd	%xmm2, %xmm2, %xmm2
	vmulsd	.LC13_12(%rip), %xmm2, %xmm2
	vmovapd	%xmm11, %xmm3
	vsubsd	%xmm13, %xmm3, %xmm3
	vmulsd	%xmm3, %xmm3, %xmm3
	vmulsd	.LC1_4(%rip), %xmm3, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2		/* beta2 */

	/* beta3 = 13/12 (c-2d+e)^2 + 1/4 (3c-4d+e)^2 */
	vmulsd	%xmm15, %xmm13, %xmm0
	vmovapd	%xmm12, %xmm3
	vsubsd	%xmm0, %xmm3, %xmm3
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
	vmovapd	%xmm1, %xmm0
	vsubsd	%xmm3, %xmm0, %xmm0
	vandpd	.LCabs(%rip), %xmm0, %xmm0

	/* r_k = 1 + tau5 / (beta_k + 1e-36) */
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

	/* ---------------- plus side ---------------- */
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
	vaddsd	%xmm8, %xmm7, %xmm7		/* sum w_k P_k */

	vmovsd	FLAT(%rbp), %xmm9
	vsubsd	%xmm12, %xmm7, %xmm7
	vmulsd	%xmm9, %xmm7, %xmm7
	vaddsd	%xmm12, %xmm7, %xmm7		/* q+ (xmm7) */

	/* ---------------- minus side ---------------- */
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
	vaddsd	%xmm1, %xmm0, %xmm0		/* sum w_k M_k */

	vmovsd	FLAT(%rbp), %xmm9
	vsubsd	%xmm12, %xmm0, %xmm0
	vmulsd	%xmm9, %xmm0, %xmm0
	vaddsd	%xmm12, %xmm0, %xmm0		/* q- (xmm0) */

	/* if (q+ - q0)(q0 - q-) <= 0 then both = q0 */
	vmovapd	%xmm7, %xmm1
	vsubsd	%xmm12, %xmm1, %xmm1
	vmovapd	%xmm12, %xmm2
	vsubsd	%xmm0, %xmm2, %xmm2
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

/* --------- face f = C (only once C >= 0) --------- */
	movq	VC(%rbp), %rax
	testq	%rax, %rax
	js	.Lshift

	leaq	QPP(%rbp), %r12			/* V_L */
	leaq	QMC(%rbp), %r13			/* V_R */

	/* floors on density and pressure */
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

	/* destination &flux[5*f] */
	movq	VC(%rbp), %rax
	imulq	$40, %rax, %rax
	addq	VFL(%rbp), %rax
	movq	%rax, %r14

	/* default: zero Riemann flux */
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14)
	vmovsd	%xmm0, 8(%r14)
	vmovsd	%xmm0, 16(%r14)
	vmovsd	%xmm0, 24(%r14)
	vmovsd	%xmm0, 32(%r14)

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

/* ---- conserved states, physical fluxes, sound speeds ---- */
	/* left state */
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

	vmovsd	%xmm8, FL+0(%rbp)
	vmovapd	%xmm8, %xmm9
	vmulsd	%xmm2, %xmm9, %xmm9
	vaddsd	%xmm5, %xmm9, %xmm9
	vmovsd	%xmm9, FL+8(%rbp)
	vmovapd	%xmm8, %xmm9
	vmulsd	%xmm3, %xmm9, %xmm9
	vmovsd	%xmm9, FL+16(%rbp)
	vmovapd	%xmm8, %xmm9
	vmulsd	%xmm4, %xmm9, %xmm9
	vmovsd	%xmm9, FL+24(%rbp)
	vmovapd	%xmm7, %xmm9
	vaddsd	%xmm5, %xmm9, %xmm9
	vmulsd	%xmm2, %xmm9, %xmm9
	vmovsd	%xmm9, FL+32(%rbp)

	vmovsd	40(%r12), %xmm9			/* gamma */
	vmulsd	%xmm5, %xmm9, %xmm9
	vdivsd	%xmm1, %xmm9, %xmm9
	vsqrtsd	%xmm9, %xmm9, %xmm9
	vmovsd	%xmm9, VCL(%rbp)

	/* right state */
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

	vmovsd	%xmm8, FR+0(%rbp)
	vmovapd	%xmm8, %xmm9
	vmulsd	%xmm2, %xmm9, %xmm9
	vaddsd	%xmm5, %xmm9, %xmm9
	vmovsd	%xmm9, FR+8(%rbp)
	vmovapd	%xmm8, %xmm9
	vmulsd	%xmm3, %xmm9, %xmm9
	vmovsd	%xmm9, FR+16(%rbp)
	vmovapd	%xmm8, %xmm9
	vmulsd	%xmm4, %xmm9, %xmm9
	vmovsd	%xmm9, FR+24(%rbp)
	vmovapd	%xmm7, %xmm9
	vaddsd	%xmm5, %xmm9, %xmm9
	vmulsd	%xmm2, %xmm9, %xmm9
	vmovsd	%xmm9, FR+32(%rbp)

	vmovsd	40(%r13), %xmm9
	vmulsd	%xmm5, %xmm9, %xmm9
	vdivsd	%xmm1, %xmm9, %xmm9
	vsqrtsd	%xmm9, %xmm9, %xmm9
	vmovsd	%xmm9, VCR(%rbp)

	/* S_L, S_R */
	vmovsd	8(%r12), %xmm0
	vmovsd	VCL(%rbp), %xmm1
	vmovsd	8(%r13), %xmm2
	vmovsd	VCR(%rbp), %xmm3
	vmovapd	%xmm0, %xmm4
	vsubsd	%xmm1, %xmm4, %xmm4
	vmovapd	%xmm2, %xmm5
	vsubsd	%xmm3, %xmm5, %xmm5
	vminsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, VSL(%rbp)
	vmovapd	%xmm0, %xmm4
	vaddsd	%xmm1, %xmm4, %xmm4
	vmovapd	%xmm2, %xmm5
	vaddsd	%xmm3, %xmm5, %xmm5
	vmaxsd	%xmm5, %xmm4, %xmm4
	vmovsd	%xmm4, VSR(%rbp)

	/* choose HLL when hybrid and a neighbouring cell is flagged */
	movq	VHY(%rbp), %rax
	testq	%rax, %rax
	je	.Lhllc
	movq	VC(%rbp), %rax
	movq	VSH(%rbp), %rcx
	movq	(%rcx,%rax,8), %rdx		/* shock[f] = cell f-1 */
	testq	%rdx, %rdx
	jne	.Lhll
	movq	8(%rcx,%rax,8), %rdx		/* shock[f+1] = cell f */
	testq	%rdx, %rdx
	jne	.Lhll

/* ========================== HLLC ========================== */
.Lhllc:
	vmovsd	VSL(%rbp), %xmm0
	vsubsd	8(%r12), %xmm0, %xmm0		/* N_L */
	vmovsd	VSR(%rbp), %xmm1
	vsubsd	8(%r13), %xmm1, %xmm1		/* N_R */

	vmovsd	(%r13), %xmm2			/* rho_R */
	vmulsd	8(%r13), %xmm2, %xmm3
	vmulsd	%xmm1, %xmm3, %xmm3		/* rho_R u_R N_R */
	vmovsd	(%r12), %xmm4			/* rho_L */
	vmulsd	8(%r12), %xmm4, %xmm5
	vmulsd	%xmm0, %xmm5, %xmm5		/* rho_L u_L N_L */
	vsubsd	%xmm5, %xmm3, %xmm3
	vaddsd	32(%r12), %xmm3, %xmm3
	vsubsd	32(%r13), %xmm3, %xmm3
	vmulsd	%xmm1, %xmm2, %xmm6		/* rho_R N_R */
	vmulsd	%xmm0, %xmm4, %xmm7		/* rho_L N_L */
	vmovapd	%xmm6, %xmm8
	vsubsd	%xmm7, %xmm8, %xmm8
	vdivsd	%xmm8, %xmm3, %xmm3		/* q* */
	vmovsd	%xmm3, VQS(%rbp)

	vmovapd	%xmm3, %xmm8
	vsubsd	8(%r12), %xmm8, %xmm8
	vmulsd	%xmm7, %xmm8, %xmm8
	vaddsd	32(%r12), %xmm8, %xmm8		/* p* */
	vmovsd	%xmm8, VPS(%rbp)

	vmovsd	VSL(%rbp), %xmm9
	vsubsd	%xmm3, %xmm9, %xmm9		/* D_L */
	vmovsd	VSR(%rbp), %xmm10
	vsubsd	%xmm3, %xmm10, %xmm10		/* D_R */

	/* U*_L */
	vmovapd	%xmm7, %xmm11
	vdivsd	%xmm9, %xmm11, %xmm11		/* rho_L N_L / D_L */
	vmovsd	%xmm11, USL+0(%rbp)
	vmovapd	%xmm11, %xmm12
	vmulsd	%xmm3, %xmm12, %xmm12
	vmovsd	%xmm12, USL+8(%rbp)
	vmovapd	%xmm11, %xmm12
	vmulsd	16(%r12), %xmm12, %xmm12
	vmovsd	%xmm12, USL+16(%rbp)
	vmovapd	%xmm11, %xmm12
	vmulsd	24(%r12), %xmm12, %xmm12
	vmovsd	%xmm12, USL+24(%rbp)
	vmovsd	VEL(%rbp), %xmm12
	vmulsd	%xmm0, %xmm12, %xmm12		/* E_L N_L */
	vmovapd	%xmm8, %xmm13
	vmulsd	%xmm3, %xmm13, %xmm13		/* p* q* */
	vaddsd	%xmm13, %xmm12, %xmm12
	vmovsd	32(%r12), %xmm13
	vmulsd	8(%r12), %xmm13, %xmm13		/* p_L u_L */
	vsubsd	%xmm13, %xmm12, %xmm12
	vdivsd	%xmm9, %xmm12, %xmm12
	vmovsd	%xmm12, USL+32(%rbp)

	/* U*_R */
	vmovapd	%xmm6, %xmm11
	vdivsd	%xmm10, %xmm11, %xmm11		/* rho_R N_R / D_R */
	vmovsd	%xmm11, USR+0(%rbp)
	vmovapd	%xmm11, %xmm12
	vmulsd	%xmm3, %xmm12, %xmm12
	vmovsd	%xmm12, USR+8(%rbp)
	vmovapd	%xmm11, %xmm12
	vmulsd	16(%r13), %xmm12, %xmm12
	vmovsd	%xmm12, USR+16(%rbp)
	vmovapd	%xmm11, %xmm12
	vmulsd	24(%r13), %xmm12, %xmm12
	vmovsd	%xmm12, USR+24(%rbp)
	vmovsd	VER(%rbp), %xmm12
	vmulsd	%xmm1, %xmm12, %xmm12		/* E_R N_R */
	vmovapd	%xmm8, %xmm13
	vmulsd	%xmm3, %xmm13, %xmm13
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

	vmovsd	VQS(%rbp), %xmm1
	vxorpd	%xmm0, %xmm0, %xmm0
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
	leaq	FL(%rbp), %rax
	vaddsd	(%rax,%rbx,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rbx,8)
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
	leaq	FR(%rbp), %rax
	vaddsd	(%rax,%rbx,8), %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rbx,8)
	incq	%rbx
	cmpq	$5, %rbx
	jl	.Lhllc_r
	jmp	.Lvisc

/* ====================== HLL (hybrid shock) ====================== */
.Lhll:
	vxorpd	%xmm0, %xmm0, %xmm0
	vmovsd	VSL(%rbp), %xmm1
	vcomisd	%xmm0, %xmm1
	ja	.Lcopy_FL			/* S_L > 0 */
	vmovsd	VSR(%rbp), %xmm1
	vxorpd	%xmm0, %xmm0, %xmm0
	vcomisd	%xmm0, %xmm1
	jb	.Lcopy_FR			/* S_R < 0 */

	vmovsd	VSL(%rbp), %xmm10
	vmovsd	VSR(%rbp), %xmm11
	vmovapd	%xmm11, %xmm12
	vsubsd	%xmm10, %xmm12, %xmm12		/* S_R - S_L */
	vmovapd	%xmm11, %xmm13
	vmulsd	%xmm10, %xmm13, %xmm13		/* S_R S_L */
	xorl	%ebx, %ebx
.Lhll_l:
	leaq	FL(%rbp), %rax
	vmovsd	(%rax,%rbx,8), %xmm0
	vmulsd	%xmm11, %xmm0, %xmm0
	leaq	FR(%rbp), %rax
	vmovsd	(%rax,%rbx,8), %xmm1
	vmulsd	%xmm10, %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm0
	leaq	UR(%rbp), %rax
	vmovsd	(%rax,%rbx,8), %xmm1
	leaq	UL(%rbp), %rax
	vsubsd	(%rax,%rbx,8), %xmm1, %xmm1
	vmulsd	%xmm13, %xmm1, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0
	vdivsd	%xmm12, %xmm0, %xmm0
	vmovsd	%xmm0, (%r14,%rbx,8)
	incq	%rbx
	cmpq	$5, %rbx
	jl	.Lhll_l
	jmp	.Lvisc

.Lcopy_FL:
	xorl	%ebx, %ebx
.Lcfl:
	leaq	FL(%rbp), %rax
	vmovsd	(%rax,%rbx,8), %xmm0
	vmovsd	%xmm0, (%r14,%rbx,8)
	incq	%rbx
	cmpq	$5, %rbx
	jl	.Lcfl
	jmp	.Lvisc

.Lcopy_FR:
	xorl	%ebx, %ebx
.Lcfr:
	leaq	FR(%rbp), %rax
	vmovsd	(%rax,%rbx,8), %xmm0
	vmovsd	%xmm0, (%r14,%rbx,8)
	incq	%rbx
	cmpq	$5, %rbx
	jl	.Lcfr

/* =================== artificial viscosity =================== */
/* Uses the unreconstructed cells A = C-1 and B = C.
   W = (rho, rho u, E) adds to mass, x-momentum and energy only. */
.Lvisc:
	movq	VCP(%rbp), %r15			/* &cell C   (B) */
	leaq	-56(%r15), %r13			/* &cell C-1 (A) */

	vmovsd	8(%r13), %xmm0
	vsubsd	8(%r15), %xmm0, %xmm0		/* u_A - u_B */
	vxorpd	%xmm1, %xmm1, %xmm1
	vmaxsd	%xmm1, %xmm0, %xmm0
	vmulsd	VCV(%rbp), %xmm0, %xmm0		/* nu */

	/* mass */
	vmovsd	(%r13), %xmm1
	vsubsd	(%r15), %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	(%r14), %xmm1, %xmm1
	vmovsd	%xmm1, (%r14)

	/* x-momentum */
	vmovsd	(%r13), %xmm1
	vmulsd	8(%r13), %xmm1, %xmm1
	vmovsd	(%r15), %xmm2
	vmulsd	8(%r15), %xmm2, %xmm2
	vsubsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	8(%r14), %xmm1, %xmm1
	vmovsd	%xmm1, 8(%r14)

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
	vaddsd	48(%r13), %xmm1, %xmm1		/* E_A */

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
	vaddsd	48(%r15), %xmm2, %xmm2		/* E_B */

	vsubsd	%xmm2, %xmm1, %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vaddsd	32(%r14), %xmm1, %xmm1
	vmovsd	%xmm1, 32(%r14)

/* ---------- carry Q+ of cell C over to the "previous" slot ---------- */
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

	addq	$768, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size	spark_faceflux, .-spark_faceflux
	.section	.note.GNU-stack,"",@progbits
