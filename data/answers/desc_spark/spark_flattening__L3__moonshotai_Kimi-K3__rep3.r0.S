/* spark_flattening.S
 *
 * Flattening coefficient (PPM-style, Miller & Colella) for cells 0..n-1.
 * q holds n+6 cells (-3..n+2), 7 doubles per cell:
 *   0 density, 1 x-vel, 2 y-vel, 3 z-vel, 4 pressure, 5 gamma, 6 e_int
 *
 * System V: rdi = n, rsi = q, rdx = flat
 */

	.text
	.globl	spark_flattening
	.type	spark_flattening, @function

/*
 * Compute the candidate flattening value for a single j.
 * Result is left in xmm2 low lane.  Uses xmm0-xmm5.
 * Constants: xmm8 = |x| mask, xmm9 = 1e-99, xmm10 = 0.85,
 *            xmm11 = 0.75, xmm12 = 0.85-0.75, xmm13 = 0.5,
 *            xmm14 = 1.0, xmm15 = 0.0
 * r8 points at the density of cell i; offsets are byte offsets from r8.
 */
.macro CALCJ OFF_P1, OFF_PM1, OFF_P2, OFF_PM2, OFF_G, OFF_PJ, OFF_U1, OFF_UM1
	/* d = |p[j+1] - p[j-1]| */
	movsd	\OFF_P1(%r8), %xmm0
	subsd	\OFF_PM1(%r8), %xmm0
	andpd	%xmm8, %xmm0
	movaps	%xmm0, %xmm4		/* xmm4 = d */

	/* denom = max(|p[j+2] - p[j-2]|, 1e-99) */
	movsd	\OFF_P2(%r8), %xmm1
	subsd	\OFF_PM2(%r8), %xmm1
	andpd	%xmm8, %xmm1
	maxsd	%xmm9, %xmm1
	divsd	%xmm1, %xmm0		/* xmm0 = beta = d/denom */

	/* t1 = clamp((0.85 - beta)/(0.85-0.75), 0, 1) */
	movaps	%xmm10, %xmm2
	subsd	%xmm0, %xmm2
	divsd	%xmm12, %xmm2
	maxsd	%xmm15, %xmm2
	minsd	%xmm14, %xmm2

	/* z = d / (gamma[j] * p[j]) */
	movsd	\OFF_G(%r8), %xmm1
	mulsd	\OFF_PJ(%r8), %xmm1
	movaps	%xmm4, %xmm5
	divsd	%xmm1, %xmm5		/* xmm5 = z */

	/* t2 = min((0.75 - z)/(0.75-0.25), 1) */
	movaps	%xmm11, %xmm3
	subsd	%xmm5, %xmm3
	divsd	%xmm13, %xmm3
	minsd	%xmm14, %xmm3

	/* candidate = max(t1, t2) */
	maxsd	%xmm3, %xmm2

	/* if u[j+1] < u[j-1] keep candidate, else use 1.0 */
	movsd	\OFF_UM1(%r8), %xmm0
	movsd	\OFF_U1(%r8), %xmm1
	cmpltpd	%xmm0, %xmm1		/* mask = (u[j+1] < u[j-1]) */
	movaps	%xmm1, %xmm0
	andpd	%xmm1, %xmm2		/* mask & candidate */
	andnpd	%xmm14, %xmm0		/* ~mask & 1.0 */
	orpd	%xmm0, %xmm2
.endm

spark_flattening:
	/* load constants */
	movaps	.LCabs(%rip), %xmm8
	movsd	.LC1em99(%rip), %xmm9
	movsd	.LC085(%rip), %xmm10
	movsd	.LC075(%rip), %xmm11
	movsd	.LCd085(%rip), %xmm12	/* 0.85-0.75 = 0.09999999999999997... */
	movsd	.LC05(%rip), %xmm13	/* 0.75-0.25 = 0.5 */
	movsd	.LC1(%rip), %xmm14
	xorpd	%xmm15, %xmm15

	xorl	%ecx, %ecx		/* i = 0 */
	leaq	168(%rsi), %r8		/* &q[7*3] = start of cell 0 */

.Lloop:
	/* j = i-1 */
	CALCJ 32,-80,88,-136,-16,-24,8,-104
	movaps	%xmm2, %xmm6

	/* j = i */
	CALCJ 88,-24,144,-80,40,32,64,-48
	minsd	%xmm2, %xmm6

	/* j = i+1 */
	CALCJ 144,32,200,-24,96,88,120,8
	minsd	%xmm2, %xmm6

	movsd	%xmm6, (%rdx,%rcx,8)	/* flat[i] = min of the three */

	addq	$56, %r8		/* advance one cell (7 doubles) */
	incq	%rcx
	cmpq	%rcx, %rdi
	jne	.Lloop

	ret
	.size	spark_flattening, .-spark_flattening

	.section	.rodata
	.align 16
.LCabs:
	.quad	0x7fffffffffffffff
	.quad	0x7fffffffffffffff
	.align 8
.LC1em99:
	.double	1e-99
.LC085:
	.double	0.85
.LC075:
	.double	0.75
.LCd085:
	.double	0.09999999999999998	/* 0.85 - 0.75 in double */
.LC05:
	.double	0.5
.LC1:
	.double	1.0

	.section	.note.GNU-stack,"",@progbits
