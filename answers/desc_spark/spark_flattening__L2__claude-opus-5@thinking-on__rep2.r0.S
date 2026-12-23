/* spark_flattening: SPARK/PPM-style flattening coefficients
 * void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 * q layout: 7 doubles per cell (rho,u,v,w,p,gamma,e), cells -3 .. n+2,
 *           value v of cell i at q[7*(i+3)+v].
 * x86-64 SysV, AVX/AVX2 (VEX.128 only, no AVX-512).
 */

	.text
	.globl	spark_flattening
	.type	spark_flattening, @function

/* Compute f_j into \dst, with %rax = &p_j = q + 56*(j+3) + 32.
 * Offsets from %rax:
 *    p_j      :    0      gamma_j  :    8
 *    p_{j+1}  :   56      p_{j-1}  :  -56
 *    p_{j+2}  :  112      p_{j-2}  : -112
 *    u_{j+1}  :   32      u_{j-1}  :  -80
 */
	.macro	FLATF dst
	/* dp = |p_{j+1} - p_{j-1}| */
	vmovsd	56(%rax), %xmm1
	vsubsd	-56(%rax), %xmm1, %xmm1
	vandpd	.LCabs(%rip), %xmm1, %xmm1

	/* den = max(eta, |p_{j+2} - p_{j-2}|) ; b = dp/den */
	vmovsd	112(%rax), %xmm2
	vsubsd	-112(%rax), %xmm2, %xmm2
	vandpd	.LCabs(%rip), %xmm2, %xmm2
	vmaxsd	.LCeta(%rip), %xmm2, %xmm2
	vdivsd	%xmm2, %xmm1, %xmm3		/* b_j */

	/* Z = dp / (gamma_j * p_j) */
	vmovsd	(%rax), %xmm4
	vmulsd	8(%rax), %xmm4, %xmm4
	vdivsd	%xmm4, %xmm1, %xmm5		/* Z_j */

	/* a = max(0, min(1, (0.85 - b)/(0.85 - 0.75))) */
	vmovsd	.LC085(%rip), %xmm6
	vsubsd	%xmm3, %xmm6, %xmm6
	vdivsd	.LCden1(%rip), %xmm6, %xmm6
	vminsd	.LCone(%rip), %xmm6, %xmm6
	vxorpd	%xmm0, %xmm0, %xmm0
	vmaxsd	%xmm0, %xmm6, %xmm6		/* a_j */

	/* t = max(a, min(1, (0.75 - Z)/(0.75 - 0.25))) */
	vmovsd	.LC075(%rip), %xmm7
	vsubsd	%xmm5, %xmm7, %xmm7
	vdivsd	.LCden2(%rip), %xmm7, %xmm7
	vminsd	.LCone(%rip), %xmm7, %xmm7
	vmaxsd	%xmm6, %xmm7, %xmm7

	/* f_j = (u_{j+1} < u_{j-1}) ? t : 1.0 */
	vmovsd	32(%rax), %xmm8
	vcmpltsd -80(%rax), %xmm8, %xmm8
	vmovsd	.LCone(%rip), %xmm9
	vblendvpd %xmm8, %xmm7, %xmm9, \dst
	.endm

spark_flattening:
	/* %rax <- &p_{-1} = q + 56*(-1+3) + 32 = q + 144 */
	leaq	144(%rsi), %rax
	FLATF	%xmm10				/* f_{i-1} = f_{-1} */
	addq	$56, %rax
	FLATF	%xmm11				/* f_i     = f_{0}  */

	xorl	%ecx, %ecx			/* i = 0 */
.Lloop:
	addq	$56, %rax			/* -> &p_{i+1} */
	FLATF	%xmm12				/* f_{i+1} */

	vminsd	%xmm11, %xmm10, %xmm13
	vminsd	%xmm12, %xmm13, %xmm13
	vmovsd	%xmm13, (%rdx,%rcx,8)

	vmovapd	%xmm11, %xmm10			/* slide window */
	vmovapd	%xmm12, %xmm11
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Lloop

	ret
	.size	spark_flattening, .-spark_flattening

	.section .rodata
	.align	16
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LCeta:
	.double	1e-99
.LCone:
	.double	1.0
.LC085:
	.double	0.85
.LC075:
	.double	0.75
.LCden1:
	.quad	0x3fb9999999999998		/* (double)0.85 - (double)0.75 */
.LCden2:
	.double	0.5				/* 0.75 - 0.25 (exact) */

	.section .note.GNU-stack,"",@progbits
