/* spark_flattening: void spark_flattening(long n, const double *q, double *flat)
 *   rdi = n, rsi = q, rdx = flat
 *
 * q layout: 7 doubles per cell, cells -3 .. n+2; Q(i,v) = q[7*(i+3)+v]
 *   byte address of cell ii  : p = q + 56*ii + 168
 *   Q(ii  ,PRES) = p+32   Q(ii  ,GAMC) = p+40
 *   Q(ii+1,PRES) = p+88   Q(ii-1,PRES) = p-24
 *   Q(ii+2,PRES) = p+144  Q(ii-2,PRES) = p-80
 *   Q(ii+1,VELX) = p+64   Q(ii-1,VELX) = p-48
 */

	.text
	.globl	spark_flattening
	.type	spark_flattening, @function

/* Register conventions inside the body:
 *   xmm8  = [1.0, 1.0]
 *   xmm9  = [0.85, 0.75]
 *   xmm10 = [0.85-0.75, 0.75-0.25] = [0x3FB9999999999998, 0.5]
 *   xmm12 = [0x7fffffffffffffff x2]   (abs mask)
 *   xmm13 = 1e-99 (low lane)
 *   xmm14 = 0.0
 *   xmm5  = f(i-1), xmm7 = f(i), xmm0 = f(i+1)
 *   scratch: xmm0, xmm1, xmm2, xmm3, xmm4, xmm6
 *   rax   = byte pointer to the cell whose f is being computed
 */
	.macro	FCALC
	vmovsd	88(%rax), %xmm1			/* P(ii+1)            */
	vsubsd	-24(%rax), %xmm1, %xmm1		/* dp  = P+1 - P-1    */
	vmovsd	144(%rax), %xmm2		/* P(ii+2)            */
	vsubsd	-80(%rax), %xmm2, %xmm2		/* dp2 = P+2 - P-2    */
	vandpd	%xmm12, %xmm1, %xmm1		/* ad  = |dp|         */
	vandpd	%xmm12, %xmm2, %xmm2		/* ad2 = |dp2|        */
	vmaxsd	%xmm13, %xmm2, %xmm2		/* ad2 > 1e-99 ? ad2 : 1e-99 */
	vmovsd	40(%rax), %xmm6			/* gamc               */
	vmulsd	32(%rax), %xmm6, %xmm6		/* gamc * pres        */
	vunpcklpd %xmm6, %xmm2, %xmm2		/* [ad2m, gamc*pres]  */
	vmovddup %xmm1, %xmm3			/* [ad, ad]           */
	vdivpd	%xmm2, %xmm3, %xmm3		/* [beta, z]          */
	vsubpd	%xmm3, %xmm9, %xmm4		/* [0.85-beta, 0.75-z]*/
	vdivpd	%xmm10, %xmm4, %xmm4		/* [f, fz] unclamped  */
	vminpd	%xmm8, %xmm4, %xmm4		/* min(.,1.0)         */
	vmaxpd	%xmm14, %xmm4, %xmm4		/* max(.,0.0)         */
	vpermilpd $1, %xmm4, %xmm3		/* [fz, f]            */
	vmaxsd	%xmm3, %xmm4, %xmm4		/* f = f > fz ? f : fz*/
	vmovsd	64(%rax), %xmm0			/* VELX(ii+1)         */
	vcmpltsd -48(%rax), %xmm0, %xmm0	/* mask: VX+1 < VX-1  */
	vblendvpd %xmm0, %xmm4, %xmm8, %xmm0	/* mask ? f : 1.0     */
	.endm

spark_flattening:
	testq	%rdi, %rdi
	jle	.Lret

	vmovapd	.LCone(%rip), %xmm8
	vmovapd	.LCnum(%rip), %xmm9
	vmovapd	.LCden(%rip), %xmm10
	vmovapd	.LCabs(%rip), %xmm12
	vmovsd	.LCtiny(%rip), %xmm13
	vxorpd	%xmm14, %xmm14, %xmm14

	leaq	112(%rsi), %rax			/* cell ii = -1 */
	FCALC
	vmovapd	%xmm0, %xmm5			/* f(-1) */
	addq	$56, %rax			/* cell ii = 0  */
	FCALC
	vmovapd	%xmm0, %xmm7			/* f(0)  */
	addq	$56, %rax			/* cell ii = 1  */

	.p2align 4
.Lloop:
	FCALC					/* xmm0 = f(i+1) */
	vminsd	%xmm5, %xmm8, %xmm1		/* m = min(1.0, f(i-1)) */
	vminsd	%xmm7, %xmm1, %xmm1		/* m = min(m,  f(i))    */
	vminsd	%xmm0, %xmm1, %xmm1		/* m = min(m,  f(i+1))  */
	vmovsd	%xmm1, (%rdx)
	vmovapd	%xmm7, %xmm5
	vmovapd	%xmm0, %xmm7
	addq	$56, %rax
	addq	$8, %rdx
	decq	%rdi
	jne	.Lloop
.Lret:
	ret
	.size	spark_flattening, .-spark_flattening

	.section .rodata
	.align	16
.LCone:					/* [1.0, 1.0] */
	.quad	0x3FF0000000000000
	.quad	0x3FF0000000000000
.LCnum:					/* [0.85, 0.75] */
	.quad	0x3FEB333333333333
	.quad	0x3FE8000000000000
.LCden:					/* [0.85-0.75 (exact), 0.75-0.25] */
	.quad	0x3FB9999999999998
	.quad	0x3FE0000000000000
.LCabs:
	.quad	0x7FFFFFFFFFFFFFFF
	.quad	0x7FFFFFFFFFFFFFFF
	.align	8
.LCtiny:
	.double	1e-99
	.section	.note.GNU-stack,"",@progbits
