/*
 * spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                double dt, double dx, double c1, double c2, double c3,
 *                double smalldens, double smalle)
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * s0 / s: 6 doubles per cell  (rho, vx, vy, vz, E, e)
 * flux  : 5 doubles per face  (mass, x-mom, y-mom, z-mom, energy)
 *
 * Per cell i:
 *   U0[k] = rho0 * value_k          (U0[0] = rho0)
 *   Us[k] = rho  * value_k          (Us[0] = rho)
 *   W[k]  = c1*U0[k] + c2*Us[k] + c3*(-(dt/dx)*(flux[i+1][k]-flux[i][k]))
 *   rho' = max(W[0], smalldens)
 *   v'   = W[1..3]/rho'
 *   E'   = max(W[4]/rho', smalle)
 *   e'   = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
 *
 * max(a,b) is implemented as (a < b) ? b : a using a compare mask and the
 * identity  max(a,b) = a ^ ((a ^ b) & (a < b)),  which uses only symmetric
 * AND/XOR (no ANDNOT) and matches std::max() for every input, NaN included.
 */

	.section	.rodata
	.align	8
.Lnegone:
	.double	-1.0
.Lhalf:
	.double	0.5

	.text

/*
 * WK soff, foff, dst
 *   dst = c1*rho0*s0[soff] + c2*rho*s[soff]
 *         + c3 * (-(dt/dx) * (flux[i+1][k] - flux[i][k]))
 * soff : byte offset of component k inside a cell (8, 16, 24, 32)
 * foff : byte offset of flux[i+1][k] from the flux[i] base pointer
 * scratch: xmm7, xmm8, xmm9
 */
	.macro	WK	soff, foff, dst
	movsd	\foff(%rcx), %xmm7		/* flux[i+1][k] */
	subsd	\soff(%rcx), %xmm7		/* dF */
	mulsd	%xmm0, %xmm7			/* (-(dt/dx))*dF */
	mulsd	%xmm4, %xmm7			/* c3 * (...)   */

	movsd	\soff(%rsi), %xmm8		/* v0 */
	mulsd	(%rsi), %xmm8			/* U0[k] */
	mulsd	%xmm2, %xmm8			/* c1*U0[k] */

	movsd	\soff(%rdx), %xmm9		/* v */
	mulsd	(%rdx), %xmm9			/* Us[k] */
	mulsd	%xmm3, %xmm9			/* c2*Us[k] */

	addsd	%xmm9, %xmm8
	addsd	%xmm7, %xmm8			/* W[k] */
	movapd	%xmm8, \dst
	.endm

	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
spark_rkupdate:
	testq	%rdi, %rdi
	jle	.Ldone

	/* r = -(dt/dx) */
	mulsd	.Lnegone(%rip), %xmm0		/* -dt */
	divsd	%xmm1, %xmm0			/* -(dt/dx) */

	.p2align 4
.Lloop:
	/* ---------- W[1..4] ---------- */
	WK	8, 48, %xmm10			/* x-momentum */
	WK	16, 56, %xmm11			/* y-momentum */
	WK	24, 64, %xmm12			/* z-momentum */
	WK	32, 72, %xmm13			/* energy */

	/* ---------- W[0] = c1*rho0 + c2*rho + c3*(r*dF0) ---------- */
	movsd	48(%rcx), %xmm7			/* flux[i+1][0] */
	subsd	0(%rcx), %xmm7			/* dF0 */
	mulsd	%xmm0, %xmm7
	mulsd	%xmm4, %xmm7			/* c3 * (...) */

	movsd	0(%rsi), %xmm8			/* rho0 */
	mulsd	%xmm2, %xmm8			/* c1*rho0 */

	movsd	0(%rdx), %xmm9			/* rho */
	mulsd	%xmm3, %xmm9			/* c2*rho */

	addsd	%xmm9, %xmm8
	addsd	%xmm7, %xmm8			/* W0 in xmm8 */

	/* ---------- rho' = max(W0, smalldens) ---------- */
	movapd	%xmm8, %xmm7
	cmpltsd	%xmm5, %xmm7			/* mask = (W0 < smalldens) */
	movapd	%xmm8, %xmm9
	xorpd	%xmm5, %xmm9			/* W0 ^ smalldens */
	andpd	%xmm7, %xmm9			/* mask & (W0^smalldens) */
	xorpd	%xmm9, %xmm8			/* rho' */
	movsd	%xmm8, 0(%rdx)

	/* ---------- vx' and vx'^2 ---------- */
	movapd	%xmm10, %xmm9
	divsd	%xmm8, %xmm9			/* vx' */
	movsd	%xmm9, 8(%rdx)
	mulsd	%xmm9, %xmm9			/* vx'^2 */
	movapd	%xmm9, %xmm15

	/* ---------- vy' and vy'^2 ---------- */
	movapd	%xmm11, %xmm10
	divsd	%xmm8, %xmm10			/* vy' */
	movsd	%xmm10, 16(%rdx)
	mulsd	%xmm10, %xmm10			/* vy'^2 */
	addsd	%xmm10, %xmm15

	/* ---------- vz' and vz'^2 ---------- */
	movapd	%xmm12, %xmm11
	divsd	%xmm8, %xmm11			/* vz' */
	movsd	%xmm11, 24(%rdx)
	mulsd	%xmm11, %xmm11			/* vz'^2 */
	addsd	%xmm11, %xmm15			/* vx'^2+vy'^2+vz'^2 */

	/* ---------- E' = max(W4/rho', smalle) ---------- */
	movapd	%xmm13, %xmm12
	divsd	%xmm8, %xmm12			/* W4/rho' */
	movapd	%xmm12, %xmm13
	cmpltsd	%xmm6, %xmm13			/* mask = (W4/rho' < smalle) */
	movapd	%xmm12, %xmm14
	xorpd	%xmm6, %xmm14
	andpd	%xmm13, %xmm14
	xorpd	%xmm14, %xmm12			/* E' */
	movsd	%xmm12, 32(%rdx)

	/* ---------- e' = max(E' - 0.5*sum, smalle) ---------- */
	mulsd	.Lhalf(%rip), %xmm15		/* 0.5*sum */
	movapd	%xmm12, %xmm13
	subsd	%xmm15, %xmm13			/* E' - 0.5*sum */
	movapd	%xmm13, %xmm14
	cmpltsd	%xmm6, %xmm14			/* mask */
	movapd	%xmm13, %xmm15
	xorpd	%xmm6, %xmm15
	andpd	%xmm14, %xmm15
	xorpd	%xmm15, %xmm13			/* e' */
	movsd	%xmm13, 40(%rdx)

	/* ---------- next cell ---------- */
	addq	$48, %rsi			/* s0  += 6 doubles */
	addq	$48, %rdx			/* s   += 6 doubles */
	addq	$40, %rcx			/* flux += 5 doubles */
	decq	%rdi
	jnz	.Lloop
.Ldone:
	ret

	.size	spark_rkupdate, .-spark_rkupdate

	.section	.note.GNU-stack,"",@progbits
