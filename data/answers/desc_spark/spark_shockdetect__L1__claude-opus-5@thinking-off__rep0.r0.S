	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

/*
 * void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 *   rdi  = n          (number of real cells, >= 1)
 *   rsi  = q          (primitive state, 7 doubles per cell, cells -1 .. n)
 *   xmm0 = tiny       (> 0)
 *   rdx  = shock      (n longs, output)
 *
 * Cell j (j = -1 .. n) begins at byte offset 56*(j+1) of q.
 * Layout inside one cell:
 *   +0 rho   +8 u   +16 v   +24 w   +32 p   +40 gamma   +48 e
 *
 *   c[j] = sqrt(gamma[j]*p[j] / max(rho[j], tiny))
 *
 * For each i = 0 .. n-1:
 *   pmin = min(p[i-1],p[i],p[i+1])
 *   cmin = min(c[i-1],c[i],c[i+1])
 *   div  = 0.5*(u[i+1]-u[i-1])
 *   grad = |0.5*(p[i+1]-p[i-1])|
 *   shock[i] = (grad >= 0.5*pmin) && (-(0.1*cmin) >= div)
 *
 * The three-cell window of (p, c) is carried in registers while marching
 * forward, so each cell's sound speed -- the only expensive part, a divide
 * plus a square root -- is evaluated exactly once.
 */

/* p -> \pout, c -> \cout for the cell at byte offset \off from \base.
   Clobbers xmm14. */
	.macro	CELL	base, off, pout, cout
	vmovsd	\off+32(\base), \pout		/* p                 */
	vmulsd	\off+40(\base), \pout, \cout	/* gamma*p           */
	vmovsd	\off+0(\base), %xmm14		/* rho               */
	vmaxsd	%xmm0, %xmm14, %xmm14		/* max(rho, tiny)    */
	vdivsd	%xmm14, \cout, \cout
	vsqrtsd	\cout, \cout, \cout
	.endm

spark_shockdetect:
	testq	%rdi, %rdi
	jle	.Lret

	vmovsd	.LC_half(%rip), %xmm13		/* 0.5      */
	vmovsd	.LC_mtenth(%rip), %xmm15	/* -0.1     */
	vmovapd	.LC_absmask(%rip), %xmm8	/* |x| mask */

	movq	%rsi, %rax			/* rax -> cell i-1, with i = 0 */

	CELL	%rax, 0,  %xmm1, %xmm2		/* p[-1], c[-1] */
	CELL	%rax, 56, %xmm3, %xmm4		/* p[ 0], c[ 0] */

	.p2align 4
.Lloop:
	CELL	%rax, 112, %xmm5, %xmm6		/* p[i+1], c[i+1] */

	vminsd	%xmm3, %xmm1, %xmm9		/* min(p[i-1],p[i]) */
	vminsd	%xmm5, %xmm9, %xmm9		/* pmin             */
	vmulsd	%xmm13, %xmm9, %xmm9		/* 0.5*pmin         */

	vminsd	%xmm4, %xmm2, %xmm10		/* min(c[i-1],c[i]) */
	vminsd	%xmm6, %xmm10, %xmm10		/* cmin             */
	vmulsd	%xmm15, %xmm10, %xmm10		/* -(0.1*cmin)      */

	vsubsd	%xmm1, %xmm5, %xmm11		/* p[i+1]-p[i-1]    */
	vmulsd	%xmm13, %xmm11, %xmm11
	vandpd	%xmm8, %xmm11, %xmm11		/* grad             */

	vmovsd	120(%rax), %xmm12		/* u[i+1]           */
	vsubsd	8(%rax), %xmm12, %xmm12		/* u[i+1]-u[i-1]    */
	vmulsd	%xmm13, %xmm12, %xmm12		/* div              */

	xorl	%ecx, %ecx
	vcomisd	%xmm9, %xmm11			/* grad vs 0.5*pmin   */
	setae	%cl
	xorl	%r8d, %r8d
	vcomisd	%xmm12, %xmm10			/* -(0.1*cmin) vs div */
	setae	%r8b
	andl	%r8d, %ecx
	movq	%rcx, (%rdx)

	/* slide the window: (i-1, i) <- (i, i+1) */
	vmovapd	%xmm3, %xmm1
	vmovapd	%xmm4, %xmm2
	vmovapd	%xmm5, %xmm3
	vmovapd	%xmm6, %xmm4

	addq	$56, %rax
	addq	$8, %rdx
	decq	%rdi
	jnz	.Lloop

.Lret:
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section	.rodata
	.p2align	4
.LC_absmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
.LC_half:
	.double	0.5
.LC_mtenth:
	.double	-0.1

	.section	.note.GNU-stack,"",@progbits
