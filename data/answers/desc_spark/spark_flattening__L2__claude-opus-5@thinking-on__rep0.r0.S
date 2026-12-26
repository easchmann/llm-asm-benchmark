	.section .rodata
	.align	32
.LCabs:	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	32
.LCone:	.double	1.0
	.double	1.0
	.double	1.0
	.double	1.0
	.align	32
.LCzero:
	.double	0.0
	.double	0.0
	.double	0.0
	.double	0.0
	.align	32
.LCeta:	.double	1e-99
	.double	1e-99
	.double	1e-99
	.double	1e-99
	.align	32
.LCp85:	.double	0.85
	.double	0.85
	.double	0.85
	.double	0.85
	.align	32
.LCp75:	.double	0.75
	.double	0.75
	.double	0.75
	.double	0.75
	.align	32
/* exact value of (double)0.85 - 0.75 */
.LCd10:	.quad	0x3fb9999999999998
	.quad	0x3fb9999999999998
	.quad	0x3fb9999999999998
	.quad	0x3fb9999999999998

	.text

/* ---------------------------------------------------------------
   Vector block: computes f_j for j = j0..j0+3 into %ymm0.
   %rcx = &q[7*(j0+3)]   (base of cell j0)
   uses %ymm0-%ymm11, keeps %ymm13 (rolling A), %ymm14=0.85,
   %ymm15=0.75.
   M_d = 32B load at 8+56*d = [u,v,w,p] of cell j0+d
   --------------------------------------------------------------- */
.macro VBLOCK
	vmovupd	-104(%rcx), %ymm0		/* M_-2 */
	vmovupd	-48(%rcx), %ymm1		/* M_-1 */
	vunpckhpd %ymm1, %ymm0, %ymm2		/* B_-2 : hi lane = p_-2,p_-1 */
	vmovupd	8(%rcx), %ymm0			/* M_0  */
	vunpckhpd %ymm0, %ymm1, %ymm3		/* B_-1 */
	vunpcklpd %ymm0, %ymm1, %ymm4		/* A_-1 : lo lane = u_-1,u_0 */
	vmovupd	64(%rcx), %ymm1			/* M_1  */
	vunpckhpd %ymm1, %ymm0, %ymm5		/* B_0  */
	vmovupd	120(%rcx), %ymm0		/* M_2  */
	vunpckhpd %ymm0, %ymm1, %ymm6		/* B_1  */
	vunpcklpd %ymm0, %ymm1, %ymm7		/* A_1  */
	vmovupd	176(%rcx), %ymm1		/* M_3  */
	vunpckhpd %ymm1, %ymm0, %ymm8		/* B_2  */
	vmovupd	232(%rcx), %ymm0		/* M_4  */
	vunpckhpd %ymm0, %ymm1, %ymm9		/* B_3  */
	vunpcklpd %ymm0, %ymm1, %ymm10		/* A_3  */
	vmovupd	288(%rcx), %ymm1		/* M_5  */
	vunpckhpd %ymm1, %ymm0, %ymm11		/* B_4  */

	/* dp = |p_{j+1} - p_{j-1}| */
	vperm2f128 $0x31, %ymm9, %ymm6, %ymm0	/* P+1 */
	vperm2f128 $0x31, %ymm6, %ymm3, %ymm1	/* P-1 */
	vsubpd	%ymm1, %ymm0, %ymm0
	vandpd	.LCabs(%rip), %ymm0, %ymm0	/* dp */

	/* D = max(eta, |p_{j+2} - p_{j-2}|) */
	vperm2f128 $0x31, %ymm11, %ymm8, %ymm1	/* P+2 */
	vperm2f128 $0x31, %ymm5, %ymm2, %ymm3	/* P-2 */
	vsubpd	%ymm3, %ymm1, %ymm1
	vandpd	.LCabs(%rip), %ymm1, %ymm1
	vmaxpd	.LCeta(%rip), %ymm1, %ymm1	/* D */

	/* a = max(0, min(1, (0.85 - dp/D)/(0.85-0.75))) */
	vdivpd	%ymm1, %ymm0, %ymm2		/* b */
	vsubpd	%ymm2, %ymm14, %ymm2
	vdivpd	.LCd10(%rip), %ymm2, %ymm2
	vminpd	.LCone(%rip), %ymm2, %ymm2
	vmaxpd	.LCzero(%rip), %ymm2, %ymm2	/* a */

	/* Z = dp/(gamma_j * p_j) */
	vperm2f128 $0x31, %ymm8, %ymm5, %ymm1	/* P0 */
	vmovupd	32(%rcx), %xmm5			/* [p0,g0] */
	vmovupd	88(%rcx), %xmm3			/* [p1,g1] */
	vunpckhpd %xmm3, %xmm5, %xmm5		/* [g0,g1] */
	vmovupd	144(%rcx), %xmm6
	vmovupd	200(%rcx), %xmm8
	vunpckhpd %xmm8, %xmm6, %xmm6		/* [g2,g3] */
	vinsertf128 $1, %xmm6, %ymm5, %ymm5	/* gamma   */
	vmulpd	%ymm1, %ymm5, %ymm1		/* gamma*p */
	vdivpd	%ymm1, %ymm0, %ymm0		/* Z */

	/* cand = max(a, min(1, (0.75 - Z)/0.5)) */
	vsubpd	%ymm0, %ymm15, %ymm1
	vaddpd	%ymm1, %ymm1, %ymm1
	vminpd	.LCone(%rip), %ymm1, %ymm1
	vmaxpd	%ymm2, %ymm1, %ymm1

	/* f = (u_{j+1} < u_{j-1}) ? cand : 1 */
	vperm2f128 $0x20, %ymm7, %ymm4, %ymm2	/* U-1 */
	vperm2f128 $0x20, %ymm10, %ymm7, %ymm3	/* U+1 */
	vcmpltpd %ymm2, %ymm3, %ymm3
	vmovapd	.LCone(%rip), %ymm4
	vblendvpd %ymm3, %ymm1, %ymm4, %ymm0
.endm

/* ---------------------------------------------------------------
   Scalar single-cell f_j into %xmm0,  %r8 = &q[7*(j+3)]
   consts: xmm8=|mask| xmm9=1.0 xmm10=eta xmm11=0.85
           xmm12=0.85-0.75 xmm13=0.75 xmm14=0.0
   --------------------------------------------------------------- */
.macro SBLOCK
	vmovsd	88(%r8), %xmm0			/* p_{j+1} */
	vsubsd	-24(%r8), %xmm0, %xmm0		/* - p_{j-1} */
	vandpd	%xmm8, %xmm0, %xmm0		/* dp */
	vmovsd	144(%r8), %xmm1			/* p_{j+2} */
	vsubsd	-80(%r8), %xmm1, %xmm1		/* - p_{j-2} */
	vandpd	%xmm8, %xmm1, %xmm1
	vmaxsd	%xmm10, %xmm1, %xmm1		/* D */
	vdivsd	%xmm1, %xmm0, %xmm2		/* b */
	vsubsd	%xmm2, %xmm11, %xmm2
	vdivsd	%xmm12, %xmm2, %xmm2
	vminsd	%xmm9, %xmm2, %xmm2
	vmaxsd	%xmm14, %xmm2, %xmm2		/* a */
	vmovsd	40(%r8), %xmm3			/* gamma_j */
	vmulsd	32(%r8), %xmm3, %xmm3		/* *p_j */
	vdivsd	%xmm3, %xmm0, %xmm0		/* Z */
	vsubsd	%xmm0, %xmm13, %xmm0
	vaddsd	%xmm0, %xmm0, %xmm0
	vminsd	%xmm9, %xmm0, %xmm0
	vmaxsd	%xmm2, %xmm0, %xmm0
	vmovsd	64(%r8), %xmm4			/* u_{j+1} */
	vcmpltsd -48(%r8), %xmm4, %xmm4		/* < u_{j-1} */
	vblendvpd %xmm4, %xmm0, %xmm9, %xmm0
.endm

	.globl	spark_flattening
	.type	spark_flattening,@function
spark_flattening:
	/* rdi = n, rsi = q, rdx = flat */
	testq	%rdi, %rdi
	jle	.Ldone
	xorl	%r10d, %r10d			/* first index left to scalar */
	cmpq	$6, %rdi
	jl	.Lscalar

	vmovapd	.LCp85(%rip), %ymm14
	vmovapd	.LCp75(%rip), %ymm15

	leaq	112(%rsi), %rcx			/* cell -1 */
	VBLOCK					/* A = f_{-1..2} */
	vmovapd	%ymm0, %ymm13

	leaq	336(%rsi), %rcx			/* cell 3 */
	movq	%rdx, %r9
	leaq	-6(%rdi), %rax
	shrq	$2, %rax			/* k */
	leaq	4(,%rax,4), %r10		/* 4k+4 outputs done */
	addq	$1, %rax			/* nb = k+1 */

.Lvloop:
	VBLOCK					/* N = f_{j0..j0+3} */
	vperm2f128 $0x21, %ymm0, %ymm13, %ymm1	/* C = shift by 2 */
	vpalignr $8, %ymm13, %ymm1, %ymm2	/* B = shift by 1 */
	vminpd	%ymm2, %ymm13, %ymm3
	vminpd	%ymm1, %ymm3, %ymm3
	vmovupd	%ymm3, (%r9)
	vmovapd	%ymm0, %ymm13
	addq	$224, %rcx
	addq	$32, %r9
	decq	%rax
	jne	.Lvloop

.Lscalar:
	vmovapd	.LCabs(%rip), %xmm8
	vmovsd	.LCone(%rip), %xmm9
	vmovsd	.LCeta(%rip), %xmm10
	vmovsd	.LCp85(%rip), %xmm11
	vmovsd	.LCd10(%rip), %xmm12
	vmovsd	.LCp75(%rip), %xmm13
	vxorpd	%xmm14, %xmm14, %xmm14

	cmpq	%rdi, %r10
	jge	.Ldone

	leaq	2(%r10), %rax
	imulq	$56, %rax, %rax
	leaq	(%rsi,%rax), %r8		/* cell i_start-1 */
	SBLOCK
	vmovapd	%xmm0, %xmm5			/* f_{i-1} */
	addq	$56, %r8
	SBLOCK
	vmovapd	%xmm0, %xmm6			/* f_i */

	leaq	(%rdx,%r10,8), %r9
	movq	%rdi, %rcx
	subq	%r10, %rcx
.Lsloop:
	addq	$56, %r8
	SBLOCK					/* f_{i+1} */
	vminsd	%xmm6, %xmm5, %xmm1
	vminsd	%xmm0, %xmm1, %xmm1
	vmovsd	%xmm1, (%r9)
	addq	$8, %r9
	vmovapd	%xmm6, %xmm5
	vmovapd	%xmm0, %xmm6
	decq	%rcx
	jne	.Lsloop

.Ldone:
	vzeroupper
	ret
	.size	spark_flattening, .-spark_flattening
	.section	.note.GNU-stack,"",@progbits
