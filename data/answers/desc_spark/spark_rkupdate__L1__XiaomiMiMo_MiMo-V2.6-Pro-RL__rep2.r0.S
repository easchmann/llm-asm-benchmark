/*
 * spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                double dt, double dx, double c1, double c2, double c3,
 *                double smalldens, double smalle)
 *
 * System V AMD64 calling convention:
 *   rdi  = n                     rsi = s0            rdx = s
 *   rcx  = flux
 *   xmm0 = dt      xmm1 = dx     xmm2 = c1   xmm3 = c2   xmm4 = c3
 *   xmm5 = smalldens             xmm6 = smalle
 *
 * Storage: s0 / s have 6 doubles per cell (rho, vx, vy, vz, E, e),
 *          flux has 5 doubles per face (mass, x-mom, y-mom, z-mom, energy).
 *
 * Per cell i:
 *   U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0)
 *   Us = (rho , rho*vx , rho*vy , rho*vz , rho*E )
 *   W[k] = c1*U0[k] + c2*Us[k] + c3*(-(dt/dx)*(F[i+1][k]-F[i][k]))
 *   rho' = max(W[0], smalldens)
 *   v'   = W[1..3]/rho'
 *   E'   = max(W[4]/rho', smalle)
 *   e'   = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
 *
 * Notes: max(a,b) is implemented as (a < b) ? b : a with a bit-mask
 *        select, which agrees with std::max(a,b) exactly for all finites.
 *        No FMA is used, so the rounding follows the plain multiply/add
 *        order given above.
 */

	.section	.rodata
	.align	8
.Lnegone:
	.double	-1.0
.Lhalf:
	.double	0.5

	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
spark_rkupdate:
	testq	%rdi, %rdi
	jle	.Ldone

	/*
	 * r = -(dt/dx).  Negating dt first and then dividing by dx gives
	 * exactly the same result as negating the quotient.
	 */
	mulsd	.Lnegone(%rip), %xmm0		/* xmm0 = -dt */
	divsd	%xmm1, %xmm0			/* xmm0 = -(dt/dx) */

	.p2align 4
.Lloop:
	/* ---------- W[0] : mass, ends in xmm8 ---------- */
	movsd	40(%rcx), %xmm7			/* flux[i+1][0] */
	subsd	0(%rcx), %xmm7			/* dF0 */
	mulsd	%xmm0, %xmm7			/* (-(dt/dx))*dF0 */
	mulsd	%xmm4, %xmm7			/* c3*(...)      */
	movsd	0(%rsi), %xmm8			/* rho0 */
	mulsd	%xmm2, %xmm8			/* c1*rho0 */
	movsd	0(%rdx), %xmm10			/* rho */
	mulsd	%xmm3, %xmm10			/* c2*rho */
	addsd	%xmm10, %xmm8			/* c1*U0[0] + c2*Us[0] */
	addsd	%xmm7, %xmm8			/* W0 */

	/* ---------- W[1] : x-momentum, ends in xmm10 ---------- */
	movsd	48(%rcx), %xmm7
	subsd	8(%rcx), %xmm7
	mulsd	%xmm0, %xmm7
	mulsd	%xmm4, %xmm7
	movsd	0(%rsi), %xmm10
	mulsd	8(%rsi), %xmm10			/* rho0*vx0 */
	mulsd	%xmm2, %xmm10			/* c1*U0[1] */
	movsd	0(%rdx), %xmm14
	mulsd	8(%rdx), %xmm14			/* rho*vx */
	mulsd	%xmm3, %xmm14			/* c2*Us[1] */
	addsd	%xmm14, %xmm10
	addsd	%xmm7, %xmm10			/* W1 */

	/* ---------- W[2] : y-momentum, ends in xmm14 ---------- */
	movsd	56(%rcx), %xmm7
	subsd	16(%rcx), %xmm7
	mulsd	%xmm0, %xmm7
	mulsd	%xmm4, %xmm7
	movsd	0(%rsi), %xmm14
	mulsd	16(%rsi), %xmm14		/* rho0*vy0 */
	mulsd	%xmm2, %xmm14
	movsd	0(%rdx), %xmm15
	mulsd	16(%rdx), %xmm15		/* rho*vy */
	mulsd	%xmm3, %xmm15
	addsd	%xmm15, %xmm14
	addsd	%xmm7, %xmm14			/* W2 */

	/* ---------- W[3] : z-momentum, ends in xmm9 ---------- */
	movsd	64(%rcx), %xmm7
	subsd	24(%rcx), %xmm7
	mulsd	%xmm0, %xmm7
	mulsd	%xmm4, %xmm7
	movsd	0(%rsi), %xmm9
	mulsd	24(%rsi), %xmm9			/* rho0*vz0 */
	mulsd	%xmm2, %xmm9
	movsd	0(%rdx), %xmm13
	mulsd	24(%rdx), %xmm13		/* rho*vz */
	mulsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm9
	addsd	%xmm7, %xmm9			/* W3 */

	/* ---------- W[4] : energy, ends in xmm13 ---------- */
	movsd	72(%rcx), %xmm7
	subsd	32(%rcx), %xmm7
	mulsd	%xmm0, %xmm7
	mulsd	%xmm4, %xmm7
	movsd	0(%rsi), %xmm13
	mulsd	32(%rsi), %xmm13		/* rho0*E0 */
	mulsd	%xmm2, %xmm13
	movsd	0(%rdx), %xmm11
	mulsd	32(%rdx), %xmm11		/* rho*E */
	mulsd	%xmm3, %xmm11
	addsd	%xmm11, %xmm13
	addsd	%xmm7, %xmm13			/* W4 */

	/* ---------- rho' = max(W0, smalldens) ---------- */
	movapd	%xmm8, %xmm1
	cmpsd	$1, %xmm5, %xmm1		/* mask = (W0 < smalldens) */
	movapd	%xmm5, %xmm7
	andpd	%xmm1, %xmm7			/* smalldens where mask */
	andnpd	%xmm1, %xmm8			/* W0 where not mask */
	orpd	%xmm7, %xmm8			/* rho' */
	movsd	%xmm8, 0(%rdx)			/* s[i].rho = rho' */

	/* ---------- velocities and sum of squares (xmm15) ---------- */
	movapd	%xmm10, %xmm7
	divsd	%xmm8, %xmm7			/* vx' */
	movsd	%xmm7, 8(%rdx)
	movapd	%xmm7, %xmm15
	mulsd	%xmm7, %xmm15			/* vx'^2 */

	movapd	%xmm14, %xmm7
	divsd	%xmm8, %xmm7			/* vy' */
	movsd	%xmm7, 16(%rdx)
	movapd	%xmm7, %xmm11
	mulsd	%xmm7, %xmm11
	addsd	%xmm11, %xmm15			/* vx'^2 + vy'^2 */

	movapd	%xmm9, %xmm7
	divsd	%xmm8, %xmm7			/* vz' */
	movsd	%xmm7, 24(%rdx)
	movapd	%xmm7, %xmm11
	mulsd	%xmm7, %xmm11
	addsd	%xmm11, %xmm15			/* vx'^2+vy'^2+vz'^2 */

	/* ---------- E' = max(W4/rho', smalle) ---------- */
	movapd	%xmm13, %xmm7
	divsd	%xmm8, %xmm7			/* W4/rho' */
	movapd	%xmm7, %xmm10
	cmpsd	$1, %xmm6, %xmm10		/* mask = (W4/rho' < smalle) */
	movapd	%xmm6, %xmm11
	andpd	%xmm10, %xmm11
	andnpd	%xmm10, %xmm7
	orpd	%xmm11, %xmm7			/* E' */
	movsd	%xmm7, 32(%rdx)			/* s[i].E = E' */

	/* ---------- e' = max(E' - 0.5*sum , smalle) ---------- */
	mulsd	.Lhalf(%rip), %xmm15		/* 0.5*sum */
	movapd	%xmm7, %xmm10
	subsd	%xmm15, %xmm10			/* E' - 0.5*sum */
	movapd	%xmm10, %xmm11
	cmpsd	$1, %xmm6, %xmm11		/* mask */
	movapd	%xmm6, %xmm14
	andpd	%xmm11, %xmm14
	andnpd	%xmm11, %xmm10
	orpd	%xmm14, %xmm10			/* e' */
	movsd	%xmm10, 40(%rdx)		/* s[i].e = e' */

	/* ---------- next cell ---------- */
	addq	$48, %rsi			/* s0 += 6 doubles */
	addq	$48, %rdx			/* s  += 6 doubles */
	addq	$40, %rcx			/* flux += 5 doubles (one face) */
	decq	%rdi
	jnz	.Lloop
.Ldone:
	ret

	.size	spark_rkupdate, .-spark_rkupdate

	.section	.note.GNU-stack,"",@progbits
