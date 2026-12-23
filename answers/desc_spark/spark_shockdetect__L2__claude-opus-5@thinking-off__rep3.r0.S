	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

/* void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 *   n     -> %rdi
 *   q     -> %rsi    (points at cell -1; 7 doubles per cell, cells -1 .. n)
 *   tiny  -> %xmm0
 *   shock -> %rdx
 *
 * per-cell layout: 0:rho  1:u  2:v  3:w  4:p  5:gamma  6:eint
 * address of cell j = q + 56*(j+1)
 *
 * c_j   = sqrt(gamma_j*p_j / max(rho_j,tiny))
 * p_min = min(p_{i-1},p_i,p_{i+1}),  c_min = min(c_{i-1},c_i,c_{i+1})
 * D_i   = 0.5*(u_{i+1}-u_{i-1}),     G_i   = |0.5*(p_{i+1}-p_{i-1})|
 * shock_i = (G_i >= 0.5*p_min) && (D_i <= -0.1*c_min)
 *
 * The sound speed / pressure of each cell is evaluated once and carried in a
 * three-wide rolling window (L,C,R) so only one sqrt per iteration is needed.
 */
spark_shockdetect:
	testq	%rdi, %rdi
	jle	.Lret

	movq	%rsi, %rax			/* %rax = &cell(i-1), i = 0   */
	movsd	.LChalf(%rip), %xmm8		/*  0.5                       */
	movsd	.LCmten(%rip), %xmm9		/* -0.1                       */
	movapd	.LCabs(%rip),  %xmm10		/* sign-bit clear mask        */

	/* ---------- cell -1 :  pL -> %xmm6 , cL -> %xmm4 ---------- */
	movsd	0(%rax),  %xmm1			/* rho_{-1}                   */
	maxsd	%xmm0,    %xmm1			/* max(rho,tiny)              */
	movsd	32(%rax), %xmm6			/* p_{-1}                     */
	movsd	40(%rax), %xmm4			/* gamma_{-1}                 */
	mulsd	%xmm6,    %xmm4			/* gamma*p                    */
	divsd	%xmm1,    %xmm4			/* /max(rho,tiny)             */
	sqrtsd	%xmm4,    %xmm4			/* cL                         */

	/* ---------- cell  0 :  pC -> %xmm7 , cC -> %xmm5 ---------- */
	movsd	56(%rax), %xmm1			/* rho_0                      */
	maxsd	%xmm0,    %xmm1
	movsd	88(%rax), %xmm7			/* p_0                        */
	movsd	96(%rax), %xmm5			/* gamma_0                    */
	mulsd	%xmm7,    %xmm5
	divsd	%xmm1,    %xmm5
	sqrtsd	%xmm5,    %xmm5			/* cC                         */

	xorl	%ecx, %ecx			/* i = 0                      */

.Lloop:
	/* ---------- cell i+1 :  pR -> %xmm2 , cR -> %xmm3 --------- */
	movsd	112(%rax), %xmm1		/* rho_{i+1}                  */
	maxsd	%xmm0,     %xmm1
	movsd	144(%rax), %xmm2		/* p_{i+1}                    */
	movsd	152(%rax), %xmm3		/* gamma_{i+1}                */
	mulsd	%xmm2,     %xmm3
	divsd	%xmm1,     %xmm3
	sqrtsd	%xmm3,     %xmm3		/* cR                         */

	/* 0.5 * p_min */
	movapd	%xmm2,  %xmm11
	minsd	%xmm7,  %xmm11
	minsd	%xmm6,  %xmm11
	mulsd	%xmm8,  %xmm11

	/* -0.1 * c_min */
	movapd	%xmm3,  %xmm12
	minsd	%xmm5,  %xmm12
	minsd	%xmm4,  %xmm12
	mulsd	%xmm9,  %xmm12

	/* G_i = | 0.5*(p_{i+1} - p_{i-1}) | */
	movapd	%xmm2,  %xmm13
	subsd	%xmm6,  %xmm13
	mulsd	%xmm8,  %xmm13
	andpd	%xmm10, %xmm13

	/* D_i = 0.5*(u_{i+1} - u_{i-1}) */
	movsd	120(%rax), %xmm14
	subsd	8(%rax),   %xmm14
	mulsd	%xmm8,     %xmm14

	comisd	%xmm11, %xmm13			/* G_i  vs  0.5*p_min         */
	setae	%r9b				/* G_i >= 0.5*p_min           */
	comisd	%xmm14, %xmm12			/* -0.1*c_min  vs  D_i        */
	setae	%r10b				/* D_i <= -0.1*c_min          */
	andb	%r10b, %r9b
	movzbl	%r9b,  %r9d
	movq	%r9, (%rdx,%rcx,8)

	/* slide the rolling window one cell to the right */
	movapd	%xmm5, %xmm4			/* cL <- cC                   */
	movapd	%xmm3, %xmm5			/* cC <- cR                   */
	movapd	%xmm7, %xmm6			/* pL <- pC                   */
	movapd	%xmm2, %xmm7			/* pC <- pR                   */

	addq	$56,  %rax
	addq	$1,   %rcx
	cmpq	%rdi, %rcx
	jb	.Lloop

.Lret:
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section .rodata
	.align	16
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0
.LChalf:
	.double	0.5
.LCmten:
	.double	-0.1

	.section	.note.GNU-stack,"",@progbits
