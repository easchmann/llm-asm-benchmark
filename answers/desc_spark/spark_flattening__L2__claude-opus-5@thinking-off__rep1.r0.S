	.text
	.globl	spark_flattening
	.type	spark_flattening, @function

/* void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * Cell layout: 7 doubles [rho, u, vy, vz, p, gamma, eint];
 * value v of cell i is q[7*(i+3)+v] -> byte offset 56*(i+3) + 8*v.
 *
 * r9 points at &p_j = q + 56*(j+3) + 32.  Offsets from r9:
 *   p_{j-2}=-112  p_{j-1}=-56  p_j=0  p_{j+1}=+56  p_{j+2}=+112
 *   gamma_j=+8    u_{j-1}=-80  u_{j+1}=+32
 *
 * For j = -1 .. n:
 *   dp   = |p_{j+1} - p_{j-1}|
 *   dp2  = |p_{j+2} - p_{j-2}|
 *   b    = dp / max(eta, dp2)                       eta = 1e-99
 *   Z    = dp / (gamma_j * p_j)
 *   a    = max(0, min(1, (0.85 - b)/(0.85 - 0.75)))
 *   f_j  = (u_{j+1} < u_{j-1}) ? max(a, min(1,(0.75 - Z)/(0.75 - 0.25))) : 1
 * flat[i] = min(f_{i-1}, f_i, f_{i+1})
 */

spark_flattening:
	testq	%rdi, %rdi
	jle	.Lret

	/* constants */
	vmovsd	.Lone(%rip),  %xmm8	/* 1.0                 */
	vxorpd	%xmm9,  %xmm9,  %xmm9	/* 0.0                 */
	vmovsd	.Leta(%rip),  %xmm10	/* 1e-99               */
	vmovsd	.Lc085(%rip), %xmm11	/* 0.85                */
	vmovsd	.Ld010(%rip), %xmm12	/* 0.85 - 0.75         */
	vmovsd	.Lc075(%rip), %xmm13	/* 0.75                */
	vmovsd	.Ld050(%rip), %xmm14	/* 0.75 - 0.25 = 0.5   */
	vmovapd	.Labs(%rip),  %xmm15	/* sign-mask for fabs  */

	/* &p_j for j = -1 :  q + 56*(-1+3) + 32 = q + 144 */
	leaq	144(%rsi), %r9
	movq	$-1, %rcx		/* j */

	/* xmm5 = f_{j-2}, xmm6 = f_{j-1} : rolling history */
	vmovapd	%xmm8, %xmm5
	vmovapd	%xmm8, %xmm6

.Lloop:
	/* dp = |p_{j+1} - p_{j-1}| */
	vmovsd	-56(%r9), %xmm0
	vmovsd	 56(%r9), %xmm1
	vsubsd	%xmm0, %xmm1, %xmm1
	vandpd	%xmm15, %xmm1, %xmm1		/* xmm1 = dp */

	/* dp2 = |p_{j+2} - p_{j-2}| ; denom = max(eta, dp2) */
	vmovsd	-112(%r9), %xmm2
	vmovsd	 112(%r9), %xmm3
	vsubsd	%xmm2, %xmm3, %xmm3
	vandpd	%xmm15, %xmm3, %xmm3
	vmaxsd	%xmm10, %xmm3, %xmm3

	/* b = dp / denom */
	vdivsd	%xmm3, %xmm1, %xmm4

	/* Z = dp / (gamma_j * p_j) */
	vmovsd	(%r9), %xmm2
	vmulsd	8(%r9), %xmm2, %xmm2
	vdivsd	%xmm2, %xmm1, %xmm2		/* xmm2 = Z */

	/* a = max(0, min(1, (0.85 - b)/(0.85 - 0.75))) */
	vsubsd	%xmm4, %xmm11, %xmm4
	vdivsd	%xmm12, %xmm4, %xmm4
	vminsd	%xmm8, %xmm4, %xmm4
	vmaxsd	%xmm9, %xmm4, %xmm4		/* xmm4 = a */

	/* t = min(1, (0.75 - Z)/(0.75 - 0.25)) ; cand = max(a, t) */
	vsubsd	%xmm2, %xmm13, %xmm2
	vdivsd	%xmm14, %xmm2, %xmm2
	vminsd	%xmm8, %xmm2, %xmm2
	vmaxsd	%xmm4, %xmm2, %xmm2		/* xmm2 = candidate f */

	/* f_j = (u_{j+1} < u_{j-1}) ? cand : 1.0 */
	vmovsd	-80(%r9), %xmm0			/* u_{j-1} */
	vmovsd	 32(%r9), %xmm1			/* u_{j+1} */
	vcmpltsd %xmm0, %xmm1, %xmm3
	vblendvpd %xmm3, %xmm2, %xmm8, %xmm7	/* xmm7 = f_j */

	/* once j >= 1 we can emit flat[j-1] = min(f_{j-2}, f_{j-1}, f_j) */
	cmpq	$1, %rcx
	jl	.Lshift
	vminsd	%xmm6, %xmm5, %xmm0
	vminsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdx

.Lshift:
	vmovapd	%xmm6, %xmm5
	vmovapd	%xmm7, %xmm6

	addq	$56, %r9
	incq	%rcx
	cmpq	%rdi, %rcx
	jle	.Lloop

.Lret:
	ret
	.size	spark_flattening, .-spark_flattening

	.section	.rodata
	.align	16
.Labs:	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.Lone:	.double	1.0
.Leta:	.double	1e-99
.Lc085:	.double	0.85
.Lc075:	.double	0.75
.Ld010:	.double	0.09999999999999998
.Ld050:	.double	0.5
