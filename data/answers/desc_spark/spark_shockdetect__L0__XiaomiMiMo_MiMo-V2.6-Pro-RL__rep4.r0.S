/*
 * spark_shockdetect
 *
 *   void spark_shockdetect(long n, const double *q, double tiny, long *shock);
 *
 * System V AMD64 ABI:
 *   rdi  = n        (long)
 *   rsi  = q        (const double *)
 *   xmm0 = tiny     (double)
 *   rdx  = shock    (long *)
 *
 * Memory layout of q:
 *   cell i (i = -1 .. n) starts at  q + 56*(i+1)  bytes,  so
 *   Q(i,v) = q[7*(i+1) + v] = *(q + 56*(i+1) + 8*v), with per-cell offsets
 *       0 = DENS   8 = VELX  16 = VELY  24 = VELZ
 *      32 = PRES  40 = GAMC  48 = RHOE
 *
 * Result:  shock[i] = 1 exactly when
 *     |0.5*(p[i+1]-p[i-1])| >= 0.5*minp
 *     &&
 *     -(0.1*minc)          >= 0.5*(vx[i+1]-vx[i-1])
 * with minp/minc the minima of pres/sound over cells i-1, i, i+1
 * (minima seeded with DBL_MAX, which is irrelevant since the extrema are
 * taken over the three finite positive operands).
 */

	.text
	.globl	spark_shockdetect
	.type	spark_shockdetect, @function
spark_shockdetect:
	/* rdi = n, rsi = q, xmm0 = tiny, rdx = shock */

	movsd	.Lhalf(%rip),  %xmm1		/* 0.5                      */
	movsd	.Lm01(%rip),   %xmm2		/* -0.1  == -(0.1 * x)      */
	movsd	.Labs(%rip),   %xmm3		/* 0x7fffffffffffffff       */
	movsd	.Ldblmax(%rip),%xmm4		/* DBL_MAX                  */

	movq	%rdx, %r11			/* cursor into shock[]      */
	movq	%rsi, %r8			/* base of cell (i-1)       */
	leaq	56(%rsi),  %r9			/* base of cell  i          */
	leaq	112(%rsi), %r10			/* base of cell (i+1)       */
	xorl	%ecx, %ecx			/* i = 0                    */

	.p2align 4
.Lloop:
	/* ---------- sound speed of cell i-1 ---------- */
	movsd	(%r8), %xmm5			/* r                        */
	maxsd	%xmm0, %xmm5			/* (r > tiny) ? r : tiny    */
	movsd	40(%r8), %xmm6			/* gamma                    */
	mulsd	32(%r8), %xmm6			/* gamma * pres             */
	divsd	%xmm5, %xmm6
	sqrtsd	%xmm6, %xmm6			/* c[i-1]                   */

	/* ---------- sound speed of cell i ---------- */
	movsd	(%r9), %xmm7
	maxsd	%xmm0, %xmm7
	movsd	40(%r9), %xmm8
	mulsd	32(%r9), %xmm8
	divsd	%xmm7, %xmm8
	sqrtsd	%xmm8, %xmm8			/* c[i]                     */

	/* ---------- sound speed of cell i+1 ---------- */
	movsd	(%r10), %xmm9
	maxsd	%xmm0, %xmm9
	movsd	40(%r10), %xmm10
	mulsd	32(%r10), %xmm10
	divsd	%xmm9, %xmm10
	sqrtsd	%xmm10, %xmm10			/* c[i+1]                   */

	/* ---------- minc = min(DBL_MAX, c[i-1], c[i], c[i+1]) ---------- */
	movapd	%xmm4,  %xmm11
	minsd	%xmm6,  %xmm11
	minsd	%xmm8,  %xmm11
	minsd	%xmm10, %xmm11

	/* ---------- the three pressures ---------- */
	movsd	32(%r8),  %xmm12		/* p[i-1]                   */
	movsd	32(%r9),  %xmm13		/* p[i]                     */
	movsd	32(%r10), %xmm14		/* p[i+1]                   */

	/* ---------- minp = min(DBL_MAX, p[i-1], p[i], p[i+1]) ---------- */
	movapd	%xmm4,  %xmm15
	minsd	%xmm12, %xmm15
	minsd	%xmm13, %xmm15
	minsd	%xmm14, %xmm15

	/* ---------- divv = 0.5*(vx[i+1] - vx[i-1]) ---------- */
	movsd	8(%r10), %xmm5			/* vx[i+1]                  */
	subsd	8(%r8),  %xmm5			/* - vx[i-1]                */
	mulsd	%xmm1,   %xmm5			/* * 0.5                    */

	/* ---------- gradp = |0.5*(p[i+1] - p[i-1])| ---------- */
	movapd	%xmm14, %xmm6
	subsd	%xmm12, %xmm6
	mulsd	%xmm1,  %xmm6			/* 0.5 * (p[i+1]-p[i-1])    */
	andpd	%xmm3,  %xmm6			/* abs()                    */

	/* ---------- condition 1: gradp >= 0.5*minp ---------- */
	movapd	%xmm15, %xmm7
	mulsd	%xmm1,  %xmm7			/* 0.5 * minp               */
	ucomisd	%xmm7, %xmm6			/* compare gradp vs 0.5*minp */
	setae	%al				/* gradp >= 0.5*minp        */

	/* ---------- condition 2: -(0.1*minc) >= divv ---------- */
	movapd	%xmm11, %xmm8
	mulsd	%xmm2,  %xmm8			/* -0.1*minc == -(0.1*minc) */
	ucomisd	%xmm5, %xmm8			/* compare val vs divv      */
	setae	%bl				/* val >= divv              */

	/* ---------- shock[i] = cond1 && cond2 (0 or 1) ---------- */
	andb	%bl, %al
	movzbl	%al, %eax
	movq	%rax, (%r11)

	/* ---------- advance to the next cell window ---------- */
	addq	$56, %r8
	addq	$56, %r9
	addq	$56, %r10
	addq	$8,  %r11
	addq	$1,  %rcx
	cmpq	%rdi, %rcx
	jl	.Lloop

	ret

	.size	spark_shockdetect, .-spark_shockdetect

	.section .rodata
	.align	8
.Lhalf:		.quad	0x3fe0000000000000	/* 0.5                   */
.Lm01:		.quad	0xbfb999999999999a	/* -0.1                  */
.Labs:		.quad	0x7fffffffffffffff	/* abs mask              */
.Ldblmax:	.quad	0x7fefffffffffffff	/* DBL_MAX               */

	.section .note.GNU-stack,"",@progbits
