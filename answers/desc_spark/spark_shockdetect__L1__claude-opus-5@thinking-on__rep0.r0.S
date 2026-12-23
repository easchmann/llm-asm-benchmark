/* spark_shockdetect: shock detector for 1-D hydro sweeps
 *
 *   void spark_shockdetect(long n, const double *q, double tiny, long *shock)
 *
 *   rdi = n, rsi = q, xmm0 = tiny, rdx = shock
 *
 * q layout: 7 doubles per cell, cells -1 .. n, so cell i has base
 *           q + 56*(i+1) and fields
 *              +0  density
 *              +8  x-velocity
 *             +16  y-velocity
 *             +24  z-velocity
 *             +32  pressure
 *             +40  gamma
 *             +48  internal energy
 */

	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function

/* out = sqrt(gamma*p / max(rho,tiny)) for the cell whose base is off(base)
 * tiny is kept in %xmm0 throughout; tmp is clobbered. */
.macro	CSND base, off, out, tmp
	movsd	\off(\base), \tmp		/* rho            */
	maxsd	%xmm0, \tmp			/* max(rho, tiny) */
	movsd	(\off+40)(\base), \out		/* gamma          */
	mulsd	(\off+32)(\base), \out		/* gamma * p      */
	divsd	\tmp, \out
	sqrtsd	\out, \out
.endm

spark_shockdetect:
	testq	%rdi, %rdi
	jle	.Lret				/* n >= 1 guaranteed, but be safe */

	movq	%rdi, %rcx			/* loop counter                   */
	leaq	56(%rsi), %r8			/* %r8 = base of cell i (i = 0)   */

	/* rolling values for cells i-1 and i */
	CSND	%rsi, 0,  %xmm4, %xmm7		/* c[-1] */
	CSND	%rsi, 56, %xmm5, %xmm7		/* c[ 0] */
	movsd	32(%rsi), %xmm1			/* p[-1] */
	movsd	88(%rsi), %xmm2			/* p[ 0] */

	movsd	.Lhalf(%rip), %xmm12		/* 0.5           */
	movsd	.Ltenth(%rip), %xmm13		/* 0.1           */
	movapd	.Labsmask(%rip), %xmm14		/* |.| mask      */
	movapd	.Lsgnmask(%rip), %xmm15		/* negation mask */

	.p2align 4
.Lloop:
	/* ---- values of cell i+1 (base = %r8 + 56) ---- */
	CSND	%r8, 56, %xmm6, %xmm7		/* c[i+1] */
	movsd	88(%r8), %xmm3			/* p[i+1] */

	/* ---- pmin = min(p[i-1], p[i], p[i+1]) ---- */
	movapd	%xmm1, %xmm8
	minsd	%xmm2, %xmm8
	minsd	%xmm3, %xmm8

	/* ---- cmin = min(c[i-1], c[i], c[i+1]) ---- */
	movapd	%xmm4, %xmm9
	minsd	%xmm5, %xmm9
	minsd	%xmm6, %xmm9

	/* ---- div = 0.5 * (u[i+1] - u[i-1]) ---- */
	movsd	64(%r8), %xmm10			/* u[i+1] = (base+56)+8 */
	subsd	-48(%r8), %xmm10		/* u[i-1] = (base-56)+8 */
	mulsd	%xmm12, %xmm10

	/* ---- grad = |0.5 * (p[i+1] - p[i-1])| ---- */
	movapd	%xmm3, %xmm11
	subsd	%xmm1, %xmm11
	mulsd	%xmm12, %xmm11
	andpd	%xmm14, %xmm11

	/* ---- thresholds ---- */
	mulsd	%xmm12, %xmm8			/* 0.5 * pmin       */
	mulsd	%xmm13, %xmm9			/* 0.1 * cmin       */
	xorpd	%xmm15, %xmm9			/* -(0.1 * cmin)    */

	/* ---- shock[i] = (grad >= 0.5*pmin) && (-(0.1*cmin) >= div) ---- */
	xorl	%eax, %eax
	comisd	%xmm8, %xmm11			/* grad  vs 0.5*pmin */
	jb	.Lstore
	comisd	%xmm10, %xmm9			/* -(0.1*cmin) vs div */
	jb	.Lstore
	movl	$1, %eax
.Lstore:
	movq	%rax, (%rdx)

	/* ---- advance ---- */
	addq	$8, %rdx
	addq	$56, %r8
	movapd	%xmm2, %xmm1			/* p[i-1] <- p[i]   */
	movapd	%xmm3, %xmm2			/* p[i]   <- p[i+1] */
	movapd	%xmm5, %xmm4			/* c[i-1] <- c[i]   */
	movapd	%xmm6, %xmm5			/* c[i]   <- c[i+1] */
	decq	%rcx
	jnz	.Lloop

.Lret:
	ret
	.size	spark_shockdetect, .-spark_shockdetect

	.section .rodata
	.align	16
.Labsmask:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align	16
.Lsgnmask:
	.quad	0x8000000000000000
	.quad	0x8000000000000000
	.align	8
.Lhalf:
	.double	0.5
.Ltenth:
	.double	0.1

	.section .note.GNU-stack,"",@progbits
