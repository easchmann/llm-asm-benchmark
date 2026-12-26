	.text
	.globl	spark_flattening
	.type	spark_flattening, @function
	.align	16
spark_flattening:
	testq	%rdi, %rdi
	jle	.Lend

	/* cell i base = q + 56*(i+3);  start at ii = -1  ->  q + 112 */
	leaq	112(%rsi), %rax
	movq	%rdx, %r10			/* flat */
	movq	%rdi, %rcx
	addq	$2, %rcx			/* iterations: ii = -1 .. n */
	movq	$-2, %r11			/* index of the cell finished this iter */

	/* ---- constants ---- */
	vmovsd	.LCabs(%rip),  %xmm8		/* 0x7fffffffffffffff      */
	vmovsd	.LC2(%rip),    %xmm9		/* 2.0 == 1/(0.75-0.25)    */
	vmovsd	.LC75(%rip),   %xmm10		/* 0.75                    */
	vmovsd	.LCden(%rip),  %xmm11		/* 0.85-0.75 (exact)       */
	vmovsd	.LC1(%rip),    %xmm12		/* 1.0                     */
	vxorpd	%xmm13, %xmm13, %xmm13		/* 0.0                     */
	vmovsd	.LCtiny(%rip), %xmm14		/* 1e-99                   */
	vmovsd	.LC85(%rip),   %xmm15		/* 0.85                    */

	vmovapd	%xmm12, %xmm6			/* f(ii-2), dummy at start */
	vmovapd	%xmm12, %xmm7			/* f(ii-1), dummy at start */

	.align	16
.Lloop:
	/* offsets from cell ii:
	     PRES: ii-2:-80  ii-1:-24  ii:32  ii+1:88  ii+2:144
	     VELX: ii-1:-48  ii+1:64        GAMC(ii):40            */
	vmovsd	88(%rax), %xmm0
	vsubsd	-24(%rax), %xmm0, %xmm0		/* dp  */
	vmovsd	144(%rax), %xmm1
	vsubsd	-80(%rax), %xmm1, %xmm1		/* dp2 */
	vandpd	%xmm8, %xmm0, %xmm0		/* ad  = |dp|  */
	vandpd	%xmm8, %xmm1, %xmm1		/* ad2 = |dp2| */
	vmaxsd	%xmm14, %xmm1, %xmm1		/* ad2 > 1e-99 ? ad2 : 1e-99 */
	vdivsd	%xmm1, %xmm0, %xmm2		/* beta */

	vmovsd	40(%rax), %xmm3
	vmulsd	32(%rax), %xmm3, %xmm3		/* gamc*pres */
	vdivsd	%xmm3, %xmm0, %xmm3		/* z */

	vsubsd	%xmm2, %xmm15, %xmm4		/* 0.85 - beta     */
	vdivsd	%xmm11, %xmm4, %xmm4		/* /(0.85-0.75)    */
	vminsd	%xmm12, %xmm4, %xmm4		/* f = min(f,1.0)  */
	vmaxsd	%xmm13, %xmm4, %xmm4		/* f = max(f,0.0)  */

	vmovsd	64(%rax), %xmm5
	vcomisd	-48(%rax), %xmm5		/* velx(ii+1) vs velx(ii-1) */
	jb	.Lshock
	vmovapd	%xmm12, %xmm4			/* f = 1.0 */
	jmp	.Lhavef
.Lshock:
	vsubsd	%xmm3, %xmm10, %xmm5		/* 0.75 - z        */
	vmulsd	%xmm9, %xmm5, %xmm5		/* /(0.75-0.25)    */
	vminsd	%xmm12, %xmm5, %xmm5		/* fz = min(fz,1.0)*/
	vmaxsd	%xmm5, %xmm4, %xmm4		/* f = max(f,fz)   */
.Lhavef:
	/* cell ii-1 is complete: min(1.0, f(ii-2), f(ii-1), f(ii)) */
	vminsd	%xmm7, %xmm6, %xmm5
	vminsd	%xmm4, %xmm5, %xmm5
	vminsd	%xmm12, %xmm5, %xmm5

	testq	%r11, %r11
	js	.Lnostore
	vmovsd	%xmm5, (%r10,%r11,8)
.Lnostore:
	incq	%r11
	vmovapd	%xmm7, %xmm6
	vmovapd	%xmm4, %xmm7
	addq	$56, %rax
	decq	%rcx
	jne	.Lloop

.Lend:
	ret
	.size	spark_flattening, .-spark_flattening

	.section	.rodata
	.align	8
.LC1:	.double	1.0
.LC2:	.double	2.0
.LC75:	.double	0.75
.LC85:	.double	0.85
.LCden:	.quad	0x3fb9999999999998		/* (double)0.85 - (double)0.75 */
.LCtiny:.double	1e-99
.LCabs:	.quad	0x7fffffffffffffff
