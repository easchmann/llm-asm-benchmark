/* void spark_flattening(long n, const double *q, double *flat)
 *
 *   rdi = n, rsi = q, rdx = flat
 *
 *   q layout: 7 doubles/cell, cells -3 .. n+2
 *             v of cell i at q[7*(i+3)+v]
 *             0:rho 1:vx 2:vy 3:vz 4:p 5:gamma 6:eint
 *
 *   byte offset of cell j field 0 : q + 168 + 56*j
 *     p[j]     ->   32(cell)      u[j]     ->    8(cell)
 *     p[j+1]   ->   88(cell)      u[j+1]   ->   64(cell)
 *     p[j+2]   ->  144(cell)      u[j+2]   ->  120(cell)
 *     p[j+3]   ->  200(cell)      u[j-1]   ->  -48(cell)
 *     p[j-1]   ->  -24(cell)      gamma[j] ->   40(cell)
 *     p[j-2]   ->  -80(cell)      gamma[j+1]->  96(cell)
 *
 *   flat[i] = min( f(i-1), f(i), f(i+1) )     (f(j) <= 1 always)
 */

	.text
	.globl	spark_flattening
	.type	spark_flattening,@function

/* ------------------------------------------------------------------
 * PAIRF : compute [ f(j), f(j+1) ] into %xmm0,  %rax = cell j base
 *
 * clobbers %xmm0-%xmm5 ; reads constants %xmm6-%xmm13 ; keeps %xmm14
 * ------------------------------------------------------------------ */
	.macro	PAIRF
	vmovsd	-80(%rax), %xmm1
	vmovhpd	-24(%rax), %xmm1, %xmm1		/* C0 = [p[j-2], p[j-1]]  */
	vmovsd	32(%rax), %xmm2
	vmovhpd	88(%rax), %xmm2, %xmm2		/* C1 = [p[j]  , p[j+1]]  */
	vmovsd	144(%rax), %xmm3
	vmovhpd	200(%rax), %xmm3, %xmm3		/* C2 = [p[j+2], p[j+3]]  */

	vshufpd	$1, %xmm2, %xmm1, %xmm4		/* Pm1 = [p[j-1], p[j]  ] */
	vshufpd	$1, %xmm3, %xmm2, %xmm5		/* Pp1 = [p[j+1], p[j+2]] */
	vsubpd	%xmm4, %xmm5, %xmm5
	vandpd	%xmm8, %xmm5, %xmm5		/* d1 = |p[j+1]-p[j-1]|   */
	vsubpd	%xmm1, %xmm3, %xmm3
	vandpd	%xmm8, %xmm3, %xmm3		/* d2 = |p[j+2]-p[j-2]|   */
	vmaxpd	%xmm13, %xmm3, %xmm3		/* dd = max(d2, 1e-99)    */

	vmovsd	40(%rax), %xmm0
	vmovhpd	96(%rax), %xmm0, %xmm0		/* gamma[j], gamma[j+1]   */
	vmulpd	%xmm2, %xmm0, %xmm0		/* gp = gamma*p           */

	vdivpd	%xmm3, %xmm5, %xmm1		/* beta = d1/dd           */
	vdivpd	%xmm0, %xmm5, %xmm0		/* z    = d1/(gamma*p)    */

	vsubpd	%xmm1, %xmm11, %xmm1		/* 0.85 - beta            */
	vdivpd	%xmm12, %xmm1, %xmm1		/* / (0.85-0.75)          */
	vminpd	%xmm9, %xmm1, %xmm1		/* min(1, .)              */
	vmaxpd	%xmm10, %xmm1, %xmm1		/* f_a = max(0, .)        */

	vsubpd	%xmm0, %xmm6, %xmm0		/* 0.75 - z               */
	vmulpd	%xmm7, %xmm0, %xmm0		/* / (0.75-0.25) == *2    */
	vminpd	%xmm9, %xmm0, %xmm0		/* f_b = min(1, .)        */
	vmaxpd	%xmm0, %xmm1, %xmm1		/* max(f_a, f_b)          */

	vmovsd	64(%rax), %xmm2
	vmovhpd	120(%rax), %xmm2, %xmm2		/* u[j+1], u[j+2]         */
	vmovsd	-48(%rax), %xmm3
	vmovhpd	8(%rax), %xmm3, %xmm3		/* u[j-1], u[j]           */
	vcmpltpd %xmm3, %xmm2, %xmm2		/* mask = u[j+1]<u[j-1]   */
	vblendvpd %xmm2, %xmm1, %xmm9, %xmm0	/* mask ? max : 1.0       */
	.endm

spark_flattening:
	vmovapd	.LCabs(%rip),  %xmm8		/* |x| mask       */
	vmovapd	.LCone(%rip),  %xmm9		/* 1.0            */
	vxorpd	%xmm10, %xmm10, %xmm10		/* 0.0            */
	vmovapd	.LC085(%rip),  %xmm11		/* 0.85           */
	vmovapd	.LCden(%rip),  %xmm12		/* 0.85 - 0.75    */
	vmovapd	.LCtiny(%rip), %xmm13		/* 1e-99          */
	vmovapd	.LC075(%rip),  %xmm6		/* 0.75           */
	vmovapd	.LCtwo(%rip),  %xmm7		/* 2.0            */

	leaq	112(%rsi), %rax			/* cell j = -1    */
	PAIRF
	vmovapd	%xmm0, %xmm14			/* Fa = [f(-1), f(0)] */

	movq	%rdi, %rcx
	shrq	$1, %rcx			/* npairs = n/2   */
	je	.Ltail

	.p2align 4
.Lloop:
	addq	$112, %rax			/* j += 2         */
	PAIRF					/* Fb = [f(j), f(j+1)] */
	vshufpd	$1, %xmm0, %xmm14, %xmm1	/* [Fa.hi, Fb.lo] */
	vminpd	%xmm14, %xmm1, %xmm1
	vminpd	%xmm0, %xmm1, %xmm1
	vmovupd	%xmm1, (%rdx)
	vmovapd	%xmm0, %xmm14
	addq	$16, %rdx
	decq	%rcx
	jne	.Lloop

.Ltail:
	testl	$1, %edi			/* odd n ?        */
	je	.Ldone
	/* Fa.lo == f(n-2) ; need min(f(n-2), f(n-1), f(n)) */
	imulq	$56, %rdi, %rax
	addq	%rsi, %rax
	addq	$112, %rax			/* cell j = n-1   */
	PAIRF					/* [f(n-1), f(n)] */
	vunpckhpd %xmm0, %xmm0, %xmm1
	vminsd	%xmm0, %xmm1, %xmm1
	vminsd	%xmm14, %xmm1, %xmm1
	vmovsd	%xmm1, (%rdx)
.Ldone:
	ret
	.size	spark_flattening,.-spark_flattening

	.section .rodata
	.p2align 4
.LCabs:	.quad	0x7fffffffffffffff, 0x7fffffffffffffff
.LCone:	.double	1.0, 1.0
.LC085:	.double	0.85, 0.85
/* exact double value of (0.85 - 0.75) = 0x3FB9999999999998 (!= 0.1) */
.LCden:	.quad	0x3FB9999999999998, 0x3FB9999999999998
.LC075:	.double	0.75, 0.75
.LCtwo:	.double	2.0, 2.0
.LCtiny:.double	1e-99, 1e-99

	.section .note.GNU-stack,"",@progbits
