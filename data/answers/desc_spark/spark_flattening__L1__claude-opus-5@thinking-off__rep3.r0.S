	.text
	.globl	spark_flattening
	.type	spark_flattening, @function

/* ------------------------------------------------------------------ *
 *  CALCF : compute the per-cell flattening candidate f for the cell
 *          whose 7-double record starts at (%rcx)  (that is cell j).
 *
 *  result  : %xmm5 (low lane)
 *  clobbers: %xmm0 %xmm1 %xmm2 %xmm3 %xmm4 %xmm5
 *  live constants:
 *      %xmm6  = [0x7fff...f, 0x7fff...f]   (absolute-value mask)
 *      %xmm7  = 0.0
 *      %xmm8  = [1.0, 1.0]
 *      %xmm9  = [0.85, 0.75]
 *      %xmm10 = [0.85-0.75, 0.75-0.25]
 *      %xmm15 = 1e-99 (low lane)
 *
 *  byte offsets relative to the base of cell j
 *  (value v of cell k lives at 56*(k-j) + 8*v):
 *      p[j-2] = -80   p[j-1] = -24   p[j] = 32   p[j+1] = 88   p[j+2] = 144
 *      gamma[j] = 40  u[j-1] = -48   u[j+1] = 64
 * ------------------------------------------------------------------ */
	.macro	CALCF
	/* d1 = |p[j+1] - p[j-1]| , d2 = |p[j+2] - p[j-2]|  (packed) */
	vmovsd	88(%rcx), %xmm0
	vsubsd	-24(%rcx), %xmm0, %xmm0
	vmovsd	144(%rcx), %xmm1
	vsubsd	-80(%rcx), %xmm1, %xmm1
	vunpcklpd %xmm1, %xmm0, %xmm0		/* [d1raw, d2raw]            */
	vandpd	%xmm6, %xmm0, %xmm0		/* [d1   , d2   ]            */

	/* denominators = [max(d2,1e-99), gamma[j]*p[j]] */
	vmovsd	40(%rcx), %xmm3			/* gamma[j]                  */
	vmulsd	32(%rcx), %xmm3, %xmm3		/* gamma[j]*p[j]             */
	vunpckhpd %xmm0, %xmm0, %xmm1		/* [d2, d2]                  */
	vmaxsd	%xmm15, %xmm1, %xmm1		/* low = max(d2, 1e-99)      */
	vunpcklpd %xmm3, %xmm1, %xmm1		/* [max(d2,eps), gamma*p]    */
	vunpcklpd %xmm0, %xmm0, %xmm2		/* [d1, d1]                  */
	vdivpd	%xmm1, %xmm2, %xmm2		/* [beta, z]                 */

	/* [(0.85-beta)/(0.85-0.75) , (0.75-z)/(0.75-0.25)] , clamped to <=1 */
	vsubpd	%xmm2, %xmm9, %xmm2
	vdivpd	%xmm10, %xmm2, %xmm2
	vminpd	%xmm8, %xmm2, %xmm2

	vmaxsd	%xmm7, %xmm2, %xmm4		/* fa = max(0, min(1,...))   */
	vunpckhpd %xmm2, %xmm2, %xmm5		/* min(1,(0.75-z)/0.5)       */
	vmaxsd	%xmm4, %xmm5, %xmm5		/* fb = max(fa, that)        */

	/* f = (u[j+1] < u[j-1]) ? fb : 1.0 */
	vmovsd	64(%rcx), %xmm3
	vcmpltsd -48(%rcx), %xmm3, %xmm3
	vblendvpd %xmm3, %xmm5, %xmm8, %xmm5
	.endm

/* ------------------------------------------------------------------ *
 * void spark_flattening(long n, const double *q, double *flat)
 *                        %rdi            %rsi            %rdx
 *
 * flat[i] = min( f(i-1), f(i), f(i+1) )   (each f is already <= 1)
 * A 3-entry sliding window keeps every f computed exactly once.
 * ------------------------------------------------------------------ */
spark_flattening:
	.cfi_startproc
	testq	%rdi, %rdi
	jle	.Lret

	/* load constants */
	vmovapd	.LCabs(%rip), %xmm6
	vxorpd	%xmm7, %xmm7, %xmm7
	vmovapd	.LCone(%rip), %xmm8
	vmovapd	.LCnum(%rip), %xmm9		/* [0.85, 0.75]              */
	vmovapd	.LCsub(%rip), %xmm10		/* [0.75, 0.25]              */
	vsubpd	%xmm10, %xmm9, %xmm10		/* [0.85-0.75, 0.75-0.25]    */
	vmovsd	.LCeps(%rip), %xmm15

	/* cell k starts at q + 56*(k+3); k = -1 -> q + 112 */
	leaq	112(%rsi), %rcx
	CALCF
	vmovapd	%xmm5, %xmm13			/* f(-1)                     */
	addq	$56, %rcx			/* cell 0                    */
	CALCF
	vmovapd	%xmm5, %xmm14			/* f(0)                      */
	addq	$56, %rcx			/* cell 1                    */
	xorl	%eax, %eax

.Lloop:
	CALCF					/* f(i+1)                    */
	vminsd	%xmm13, %xmm14, %xmm0
	vminsd	%xmm0, %xmm5, %xmm0
	vmovsd	%xmm0, (%rdx,%rax,8)
	vmovapd	%xmm14, %xmm13			/* shift window              */
	vmovapd	%xmm5, %xmm14
	addq	$56, %rcx
	addq	$1, %rax
	cmpq	%rdi, %rax
	jb	.Lloop

.Lret:
	ret
	.cfi_endproc
	.size	spark_flattening, .-spark_flattening

	.section	.rodata
	.align	16
.LCabs:	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LCone:	.double	1.0
	.double	1.0
.LCnum:	.double	0.85
	.double	0.75
.LCsub:	.double	0.75
	.double	0.25
.LCeps:	.double	1e-99

	.section	.note.GNU-stack,"",@progbits
