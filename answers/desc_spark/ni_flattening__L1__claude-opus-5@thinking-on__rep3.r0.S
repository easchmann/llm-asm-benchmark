/* ni_flattening: flattening coefficient for a 1-D hydro sweep
 *
 *   void ni_flattening(long n, const double *q, double *flat)
 *
 *   rdi = n, rsi = q, rdx = flat
 *
 *   q layout: 7 doubles per cell, cells -2 .. n+1
 *             v=0 rho, v=1 u, v=2 v, v=3 w, v=4 p, v=5 gamma, v=6 e
 *             value v of cell i is at q[7*(i+2)+v]
 *
 *   cell i base  = q + 56*(i+2)   ->  rax walks it (init q+112, step 56)
 *      p[i]      =   32(rax)      gamma[i] =  40(rax)   u[i]   =   8(rax)
 *      p[i+1]    =   88(rax)      u[i+1]   =  64(rax)
 *      p[i-1]    =  -24(rax)
 *      p[i+2]    =  144(rax)      p[i-2]   = -80(rax)
 */

	.section .rodata
	.align	16
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LCone:
	.double	1.0
.LCtiny:
	.double	1e-99
.LC085:
	.double	0.85
.LC010:
	.double	0.10
.LC075:
	.double	0.75
.LC050:
	.double	0.50

	.text
	.globl	ni_flattening
	.type	ni_flattening, @function
	.align	16
ni_flattening:
	testq	%rdi, %rdi
	jle	.Lret				/* nothing to do for n <= 0 */

	leaq	112(%rsi), %rax			/* rax = base of cell 0      */
	xorl	%ecx, %ecx			/* i = 0                     */

	vmovapd	.LCabs(%rip),  %xmm14		/* |x| mask                  */
	vmovsd	.LCone(%rip),  %xmm15		/* 1.0                       */
	vxorpd	%xmm13, %xmm13, %xmm13		/* 0.0                       */
	vmovsd	.LCtiny(%rip), %xmm12		/* 1e-99                     */
	vmovsd	.LC085(%rip),  %xmm11		/* 0.85                      */
	vmovsd	.LC010(%rip),  %xmm10		/* 0.10                      */
	vmovsd	.LC075(%rip),  %xmm9		/* 0.75                      */
	vmovsd	.LC050(%rip),  %xmm8		/* 0.50                      */

	.align	16
.Lloop:
	/* d1 = |p[i+1] - p[i-1]| */
	vmovsd	88(%rax), %xmm0
	vsubsd	-24(%rax), %xmm0, %xmm0
	vandpd	%xmm14, %xmm0, %xmm0		/* xmm0 = d1                 */

	/* d2 = |p[i+2] - p[i-2]|, clamped from below by 1e-99 */
	vmovsd	144(%rax), %xmm1
	vsubsd	-80(%rax), %xmm1, %xmm1
	vandpd	%xmm14, %xmm1, %xmm1		/* xmm1 = d2                 */
	vmaxsd	%xmm12, %xmm1, %xmm1		/* max(d2, 1e-99)            */

	/* b = d1 / max(d2,tiny);  a = max(0, min(1, (0.85-b)/0.10)) */
	vdivsd	%xmm1, %xmm0, %xmm2		/* b                         */
	vsubsd	%xmm2, %xmm11, %xmm2		/* 0.85 - b                  */
	vdivsd	%xmm10, %xmm2, %xmm2		/* /0.10                     */
	vminsd	%xmm15, %xmm2, %xmm2		/* min(1, .)                 */
	vmaxsd	%xmm13, %xmm2, %xmm2		/* a = max(0, .)             */

	/* z = d1 / (gamma[i]*p[i]) */
	vmovsd	40(%rax), %xmm3			/* gamma[i]                  */
	vmulsd	32(%rax), %xmm3, %xmm3		/* gamma[i]*p[i]             */
	vdivsd	%xmm3, %xmm0, %xmm3		/* z                         */

	/* candidate = max(a, min(1, (0.75-z)/0.50)) */
	vsubsd	%xmm3, %xmm9, %xmm3		/* 0.75 - z                  */
	vdivsd	%xmm8, %xmm3, %xmm3		/* /0.50                     */
	vminsd	%xmm15, %xmm3, %xmm3		/* min(1, .)                 */
	vmaxsd	%xmm2, %xmm3, %xmm3		/* max(a, .)                 */

	/* f = (u[i+1] < u[i]) ? candidate : 1.0 ;  flat[i] = min(1, f) */
	vmovsd	8(%rax), %xmm4			/* u[i]                      */
	vmovsd	64(%rax), %xmm5			/* u[i+1]                    */
	vcmpltsd %xmm4, %xmm5, %xmm5		/* mask = u[i+1] < u[i]      */
	vblendvpd %xmm5, %xmm3, %xmm15, %xmm6
	vminsd	%xmm15, %xmm6, %xmm6		/* min(1, f)                 */
	vmovsd	%xmm6, (%rdx,%rcx,8)

	addq	$56, %rax
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jb	.Lloop

.Lret:
	ret
	.size	ni_flattening, .-ni_flattening
	.section	.note.GNU-stack,"",@progbits
