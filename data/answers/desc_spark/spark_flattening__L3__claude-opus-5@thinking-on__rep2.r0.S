/* spark_flattening: SPARK/PPM-style flattening coefficient
 *   void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -3 .. n+2
 *   v=0 rho, v=1 ux, v=2 uy, v=3 uz, v=4 p, v=5 gamma, v=6 eint
 *   cell i base = q + 56*(i+3)
 *     p[i]      -> base + 32
 *     gamma[i]  -> base + 40
 *     ux[i]     -> base + 8
 */

	.text
	.globl	spark_flattening
	.type	spark_flattening, @function

/* ---------------------------------------------------------------
 * FJ out : compute f(j) into \out ; %rcx = base address of cell j
 *
 *   d     = |p[j+1] - p[j-1]|
 *   denom = max(|p[j+2] - p[j-2]|, 1e-99)
 *   beta  = d / denom              z = d / (gamma[j]*p[j])
 *   if (ux[j+1] < ux[j-1])
 *        f = max( clamp01((0.85-beta)/(0.85-0.75)),
 *                 min1  ((0.75-z   )/(0.75-0.25)) )
 *   else f = 1
 *
 *   clobbers xmm0..xmm2
 *   constants: xmm8 = |mask|, xmm9 = 1e-99, xmm10 = [0.85,0.75]
 *              xmm11 = [0.85-0.75, 0.5], xmm12 = [1.0,1.0], xmm13 = 0
 * --------------------------------------------------------------- */
.macro	FJ out
	vmovsd	88(%rcx), %xmm0		/* p[j+1]            (56+32) */
	vsubsd	-24(%rcx), %xmm0, %xmm0	/* - p[j-1]          (-56+32) */
	vandpd	%xmm8, %xmm0, %xmm0	/* d = |dp|                   */

	vmovsd	144(%rcx), %xmm1	/* p[j+2]           (112+32) */
	vsubsd	-80(%rcx), %xmm1, %xmm1	/* - p[j-2]        (-112+32) */
	vandpd	%xmm8, %xmm1, %xmm1
	vmaxsd	%xmm9, %xmm1, %xmm1	/* denom = max(.,1e-99)      */

	vmovsd	32(%rcx), %xmm2		/* p[j]                      */
	vmulsd	40(%rcx), %xmm2, %xmm2	/* gamma[j]*p[j]             */

	vunpcklpd %xmm2, %xmm1, %xmm1	/* [denom, gamma*p]          */
	vmovddup %xmm0, %xmm0		/* [d, d]                    */
	vdivpd	%xmm1, %xmm0, %xmm0	/* [beta, z]                 */

	vsubpd	%xmm0, %xmm10, %xmm0	/* [0.85-beta, 0.75-z]       */
	vdivpd	%xmm11, %xmm0, %xmm0	/* /(0.85-0.75) , /(0.75-0.25) */
	vminpd	%xmm12, %xmm0, %xmm0	/* cap both lanes at 1       */
	vunpckhpd %xmm0, %xmm0, %xmm1	/* lane1 -> low              */
	vmaxsd	%xmm1, %xmm0, %xmm0	/* max of the two values     */
	vmaxsd	%xmm13, %xmm0, %xmm0	/* ... and with 0 (lower clamp) */

	vmovsd	64(%rcx), %xmm2		/* ux[j+1]            (56+8) */
	vcmpsd	$1, -48(%rcx), %xmm2, %xmm2	/* ux[j+1] < ux[j-1] */
	vblendvpd %xmm2, %xmm0, %xmm12, \out	/* cond ? val : 1.0  */
.endm

spark_flattening:
	testq	%rdi, %rdi
	jle	.Ldone

	vmovapd	.LCabs(%rip), %xmm8	/* [0x7fff..., 0x7fff...] */
	vmovsd	.LCtiny(%rip), %xmm9	/* 1e-99                  */
	vmovapd	.LCk1(%rip), %xmm10	/* [0.85, 0.75]           */
	vmovapd	.LCk2(%rip), %xmm11	/* [0.85-0.75, 0.5]       */
	vmovapd	.LCone(%rip), %xmm12	/* [1.0, 1.0]             */
	vxorpd	%xmm13, %xmm13, %xmm13	/* 0.0                    */

	/* cell j = -1 : q + 56*(-1+3) = q + 112 */
	leaq	112(%rsi), %rcx
	FJ	%xmm5			/* f(-1) */
	addq	$56, %rcx
	FJ	%xmm6			/* f(0)  */

	.p2align 4
.Lloop:
	addq	$56, %rcx		/* advance to cell i+1 */
	FJ	%xmm7			/* f(i+1) */

	vminsd	%xmm6, %xmm5, %xmm0
	vminsd	%xmm7, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)
	addq	$8, %rdx

	vmovapd	%xmm6, %xmm5		/* shift window */
	vmovapd	%xmm7, %xmm6

	decq	%rdi
	jne	.Lloop

.Ldone:
	ret
	.size	spark_flattening, .-spark_flattening

	.section .rodata
	.p2align 4
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.p2align 4
.LCk1:
	.quad	0x3feb333333333333	/* 0.85 */
	.quad	0x3fe8000000000000	/* 0.75 */
	.p2align 4
.LCk2:
	.quad	0x3fb9999999999998	/* exact double 0.85 - 0.75 */
	.quad	0x3fe0000000000000	/* 0.75 - 0.25 = 0.5        */
	.p2align 4
.LCone:
	.quad	0x3ff0000000000000	/* 1.0 */
	.quad	0x3ff0000000000000	/* 1.0 */
	.p2align 3
.LCtiny:
	.double	1e-99

	.section .note.GNU-stack,"",@progbits
