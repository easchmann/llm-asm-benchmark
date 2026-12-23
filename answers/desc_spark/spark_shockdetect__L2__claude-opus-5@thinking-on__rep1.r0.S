/* spark_shockdetect: shock detector
 *
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * q layout: 7 doubles per cell, cells -1 .. n, value v of cell i at q[7*(i+1)+v]
 *   0:rho 1:u 2:v 3:w 4:p 5:gamma 6:eint
 *
 * c_j   = sqrt(gamma_j*p_j/max(rho_j,tiny))
 * p_min = min(p_{i-1},p_i,p_{i+1})
 * c_min = min(c_{i-1},c_i,c_{i+1})
 * D_i   = 0.5*(u_{i+1}-u_{i-1})
 * G_i   = |0.5*(p_{i+1}-p_{i-1})|
 * shock_i = (G_i >= 0.5*p_min) && (D_i <= -0.1*c_min)
 */

	.section .rodata
	.align	16
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	8
.LChalf:
	.double	0.5
.LCm01:
	.double	-0.1

	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
spark_shockdetect:
	testq	%rdi, %rdi
	jle	.Lret

	movapd	%xmm0, %xmm15			/* tiny            */
	movsd	.LChalf(%rip), %xmm14		/* 0.5             */
	movsd	.LCm01(%rip), %xmm13		/* -0.1            */
	movapd	.LCabs(%rip), %xmm9		/* abs mask        */

	xorq	%rax, %rax			/* byte offset of cell i-1 */
	xorq	%rcx, %rcx			/* i               */

	/* c_{-1} -> xmm11 : cell at q + 0 */
	movsd	0(%rsi), %xmm0
	maxsd	%xmm15, %xmm0			/* max(rho,tiny)   */
	movsd	32(%rsi), %xmm1			/* p               */
	mulsd	40(%rsi), %xmm1			/* p*gamma         */
	divsd	%xmm0, %xmm1
	sqrtsd	%xmm1, %xmm11

	/* c_{0} -> xmm12 : cell at q + 56 */
	movsd	56(%rsi), %xmm0
	maxsd	%xmm15, %xmm0
	movsd	88(%rsi), %xmm1
	mulsd	96(%rsi), %xmm1
	divsd	%xmm0, %xmm1
	sqrtsd	%xmm1, %xmm12

	.align	16
.Lloop:
	/* c_{i+1} -> xmm10 : cell at q + rax + 112 */
	movsd	112(%rsi,%rax), %xmm0
	maxsd	%xmm15, %xmm0
	movsd	144(%rsi,%rax), %xmm1		/* p_{i+1}         */
	mulsd	152(%rsi,%rax), %xmm1		/* * gamma_{i+1}   */
	divsd	%xmm0, %xmm1
	sqrtsd	%xmm1, %xmm10

	/* c_min and threshold -0.1*c_min */
	movapd	%xmm11, %xmm2
	minsd	%xmm12, %xmm2
	minsd	%xmm10, %xmm2
	mulsd	%xmm13, %xmm2			/* -0.1*c_min      */

	/* p_min and threshold 0.5*p_min */
	movsd	32(%rsi,%rax), %xmm3		/* p_{i-1}         */
	movsd	144(%rsi,%rax), %xmm4		/* p_{i+1}         */
	movapd	%xmm3, %xmm5
	minsd	88(%rsi,%rax), %xmm5		/* min(p_{i-1},p_i)*/
	minsd	%xmm4, %xmm5
	mulsd	%xmm14, %xmm5			/* 0.5*p_min       */

	/* G_i = |0.5*(p_{i+1}-p_{i-1})| */
	subsd	%xmm3, %xmm4
	mulsd	%xmm14, %xmm4
	andpd	%xmm9, %xmm4

	/* D_i = 0.5*(u_{i+1}-u_{i-1}) */
	movsd	120(%rsi,%rax), %xmm6		/* u_{i+1}         */
	subsd	8(%rsi,%rax), %xmm6		/* - u_{i-1}       */
	mulsd	%xmm14, %xmm6

	xorl	%r8d, %r8d
	xorl	%r9d, %r9d
	comisd	%xmm5, %xmm4			/* G_i vs 0.5*p_min */
	setae	%r8b				/* G_i >= 0.5*p_min */
	comisd	%xmm2, %xmm6			/* D_i vs -0.1*c_min */
	setbe	%r9b				/* D_i <= -0.1*c_min */
	andl	%r9d, %r8d
	movq	%r8, (%rdx,%rcx,8)

	/* roll sound speeds */
	movapd	%xmm12, %xmm11
	movapd	%xmm10, %xmm12

	addq	$56, %rax
	addq	$1, %rcx
	cmpq	%rdi, %rcx
	jl	.Lloop

.Lret:
	ret
	.size	spark_shockdetect, .-spark_shockdetect
	.section	.note.GNU-stack,"",@progbits
