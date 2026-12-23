/* spark_cfldt: CFL timestep from primitive state array
 *
 *   double spark_cfldt(long n, const double *q, double dx, double cfl)
 *
 *   rdi = n, rsi = q, xmm0 = dx, xmm1 = cfl
 *
 * q layout: 7 doubles per cell: rho, u, v, w, p, gamma, eint
 *   byte offsets within a cell: rho=0, u=8, p=32, gamma=40 ; stride 56
 */

	.text
	.globl	spark_cfldt
	.type	spark_cfldt, @function
	.align	16
spark_cfldt:
	vmovsd	.LCone(%rip), %xmm2
	vdivsd	%xmm0, %xmm2, %xmm2		/* lambda = 1/dx          */
	vbroadcastsd %xmm2, %ymm4		/* lambda x4              */
	vmovapd	.LCabs(%rip), %ymm5		/* |.| mask               */
	vxorpd	%ymm6, %ymm6, %ymm6		/* R* = 0                 */

	movq	%rdi, %rdx
	subq	$4, %rdx
	jb	.Ltail

	.align	16
.Lloop4:
	/* ---- rho (offsets 0, 56, 112, 168) ---- */
	vmovsd	0(%rsi), %xmm2
	vmovhpd	56(%rsi), %xmm2, %xmm2
	vmovsd	112(%rsi), %xmm3
	vmovhpd	168(%rsi), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm2, %ymm2
	/* ---- u   (offsets 8, 64, 120, 176) ---- */
	vmovsd	8(%rsi), %xmm7
	vmovhpd	64(%rsi), %xmm7, %xmm7
	vmovsd	120(%rsi), %xmm3
	vmovhpd	176(%rsi), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm7, %ymm7
	/* ---- p   (offsets 32, 88, 144, 200) --- */
	vmovsd	32(%rsi), %xmm8
	vmovhpd	88(%rsi), %xmm8, %xmm8
	vmovsd	144(%rsi), %xmm3
	vmovhpd	200(%rsi), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm8, %ymm8
	/* ---- gamma (offsets 40, 96, 152, 208) - */
	vmovsd	40(%rsi), %xmm9
	vmovhpd	96(%rsi), %xmm9, %xmm9
	vmovsd	152(%rsi), %xmm3
	vmovhpd	208(%rsi), %xmm3, %xmm3
	vinsertf128 $1, %xmm3, %ymm9, %ymm9

	vmulpd	%ymm8, %ymm9, %ymm8		/* gamma*p                */
	vdivpd	%ymm2, %ymm8, %ymm8		/* a^2 = gamma*p/rho      */
	vsqrtpd	%ymm8, %ymm8			/* a                      */
	vandpd	%ymm5, %ymm7, %ymm7		/* |u|                    */
	vaddpd	%ymm8, %ymm7, %ymm7		/* s = |u| + a            */
	vmulpd	%ymm4, %ymm7, %ymm7		/* R = s*lambda           */
	vmaxpd	%ymm7, %ymm6, %ymm6		/* R* = max(R*, R)        */

	addq	$224, %rsi
	subq	$4, %rdx
	jae	.Lloop4

.Ltail:
	addq	$4, %rdx			/* 0..3 cells remaining   */

	/* horizontal max of ymm6 -> xmm6[0] */
	vextractf128 $1, %ymm6, %xmm3
	vmaxpd	%xmm3, %xmm6, %xmm6
	vunpckhpd %xmm6, %xmm6, %xmm3
	vmaxsd	%xmm3, %xmm6, %xmm6

	testq	%rdx, %rdx
	je	.Ldone

	.align	16
.Lloop1:
	vmovsd	32(%rsi), %xmm8			/* p                      */
	vmulsd	40(%rsi), %xmm8, %xmm8		/* gamma*p                */
	vdivsd	0(%rsi), %xmm8, %xmm8		/* a^2                    */
	vsqrtsd	%xmm8, %xmm8, %xmm8		/* a                      */
	vmovsd	8(%rsi), %xmm7			/* u                      */
	vandpd	%xmm5, %xmm7, %xmm7		/* |u|                    */
	vaddsd	%xmm8, %xmm7, %xmm7		/* s                      */
	vmulsd	%xmm4, %xmm7, %xmm7		/* R                      */
	vmaxsd	%xmm7, %xmm6, %xmm6
	addq	$56, %rsi
	decq	%rdx
	jne	.Lloop1

.Ldone:
	vxorpd	%xmm3, %xmm3, %xmm3
	vucomisd %xmm3, %xmm6
	je	.Lzero
	vdivsd	%xmm6, %xmm1, %xmm0		/* cfl / R*               */
	vzeroupper
	ret

.Lzero:
	vmovsd	.LCmax(%rip), %xmm0		/* DBL_MAX                */
	vzeroupper
	ret
	.size	spark_cfldt, .-spark_cfldt

	.section	.rodata
	.align	32
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.LCone:
	.quad	0x3ff0000000000000		/* 1.0                    */
.LCmax:
	.quad	0x7fefffffffffffff		/* DBL_MAX                */

	.section	.note.GNU-stack,"",@progbits
