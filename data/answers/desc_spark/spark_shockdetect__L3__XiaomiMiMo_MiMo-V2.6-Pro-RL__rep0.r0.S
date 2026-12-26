	.file	"spark_shockdetect.S"

/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 * System V AMD64 arguments:
 *	%rdi  = n        (number of real cells, n >= 1)
 *	%rsi  = q        (n+2 cells, 7 doubles per cell)
 *	%xmm0 = tiny     (positive)
 *	%rdx  = shock    (n 64-bit outputs)
 *
 * One cell occupies 56 bytes:
 *	+0 rho | +8 u | +16 v | +24 w | +32 p | +40 gamma | +48 e
 * The block that stores cell i starts at q + 56*(i+1).
 *
 * The core loop keeps a rolling three-cell window (i-1, i, i+1) in xmm
 * registers, so every element of q is loaded and evaluated exactly once:
 *
 *	xmm1/2/3  = p(i-1), p(i), p(i+1)
 *	xmm7/8/9  = u(i-1), u(i), u(i+1)
 *	xmm4/5/6  = cs(i-1), cs(i), cs(i+1)
 *	xmm10     = abs mask, xmm11/12 = scratch
 *	xmm13 = tiny, xmm14 = 0.5, xmm15 = -0.1
 *	%rsi = &block(i-1), %rdx = &shock[i], %rdi = remaining iterations
 */

	.text
	.p2align	4

	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

/*
 * CELL_INFO base, disp, preg, ureg, creg
 *
 * Loads rho, u, p, gamma of the cell whose block is (base+disp) and leaves
 * p in preg, u in ureg and the sound speed
 *		sqrt(gamma * p / ((rho < tiny) ? tiny : rho))
 * in creg.  Uses %xmm11 and %xmm12 as scratch.
 */
	.macro	CELL_INFO base, disp, preg, ureg, creg
	movsd	\disp+0(\base), %xmm12		/* rho   */
	movsd	\disp+8(\base), \ureg		/* u     */
	movsd	\disp+32(\base), \preg		/* p     */
	movsd	\disp+40(\base), %xmm11		/* gamma */
	maxsd	%xmm13, %xmm12			/* den = (rho < tiny) ? tiny : rho */
	mulsd	\preg, %xmm11			/* gamma * p                */
	divsd	%xmm12, %xmm11			/* (gamma * p) / den        */
	sqrtsd	%xmm11, \creg			/* sound speed              */
	.endm

spark_shockdetect:
	movapd	%xmm0, %xmm13			/* tiny          */
	movsd	.LC_half(%rip), %xmm14		/* 0.5           */
	movsd	.LC_m01(%rip), %xmm15		/* -0.1          */
	movapd	.LC_abs(%rip), %xmm10		/* abs() mask    */

	testq	%rdi, %rdi
	jle	.Lret

	/* seed the window with cells -1, 0, 1 (i = 0) */
	CELL_INFO %rsi, 0, %xmm1, %xmm7, %xmm4
	CELL_INFO %rsi, 56, %xmm2, %xmm8, %xmm5
	CELL_INFO %rsi, 112, %xmm3, %xmm9, %xmm6

.Lloop:
	/* --------------------------------------------------------------
	 * condition 1:  0.5*|p(i+1) - p(i-1)| >= 0.5*min{p(i-1),p(i),p(i+1)}
	 * -------------------------------------------------------------- */
	movsd	%xmm1, %xmm11
	minsd	%xmm2, %xmm11
	minsd	%xmm3, %xmm11
	mulsd	%xmm14, %xmm11			/* rhs1 = 0.5 * pmin        */

	movsd	%xmm3, %xmm12
	subsd	%xmm1, %xmm12
	andpd	%xmm10, %xmm12
	mulsd	%xmm14, %xmm12			/* lhs1 = 0.5 * |dp|        */

	ucomisd	%xmm11, %xmm12			/* lhs1 >= rhs1 ?           */
	setae	%al

	/* --------------------------------------------------------------
	 * condition 2:  0.5*(u(i+1) - u(i-1)) <= -0.1*min{cs(i-1),cs(i),cs(i+1)}
	 * -------------------------------------------------------------- */
	movsd	%xmm4, %xmm11
	minsd	%xmm5, %xmm11
	minsd	%xmm6, %xmm11
	mulsd	%xmm15, %xmm11			/* rhs2 = -0.1 * csmin      */

	movsd	%xmm9, %xmm12
	subsd	%xmm7, %xmm12
	mulsd	%xmm14, %xmm12			/* lhs2 = 0.5 * (u(i+1)-u(i-1)) */

	ucomisd	%xmm12, %xmm11			/* rhs2 >= lhs2 ?           */
	setae	%cl

	andb	%cl, %al			/* both conditions          */
	movzbl	%al, %eax
	movq	%rax, (%rdx)			/* shock[i] = 0 or 1        */

	addq	$8, %rdx
	addq	$56, %rsi
	decq	%rdi
	jz	.Lret

	/* slide the window: (i-1,i,i+1) -> (i,i+1,i+2) */
	movsd	%xmm2, %xmm1
	movsd	%xmm3, %xmm2
	movsd	%xmm8, %xmm7
	movsd	%xmm9, %xmm8
	movsd	%xmm5, %xmm4
	movsd	%xmm6, %xmm5

	/* pull in the new cell i+2 (its block sits at %rsi + 112) */
	CELL_INFO %rsi, 112, %xmm3, %xmm9, %xmm6

	jmp	.Lloop

.Lret:
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata
	.p2align	4
.LC_abs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LC_half:
	.double	0.5
.LC_m01:
	.double	-0.1

	.section	.note.GNU-stack,"",@progbits
