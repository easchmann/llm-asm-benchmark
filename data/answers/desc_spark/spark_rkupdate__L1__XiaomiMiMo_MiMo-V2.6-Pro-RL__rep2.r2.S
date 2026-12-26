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
 * s0, s : 6 doubles per cell  (rho, vx, vy, vz, E, e), stride 48 bytes
 * flux  : 5 doubles per face  (mass, x-mom, y-mom, z-mom, energy), stride 40
 *
 * For cell i (rcx = &flux[i]):
 *   U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0)      (from s0[i])
 *   Us = (rho , rho*vx , rho*vy , rho*vz , rho*E )          (from s[i])
 *   W[k] = c1*U0[k] + c2*Us[k] + c3 * ( -(dt/dx) * (flux[i+1][k] - flux[i][k]) )
 *   rho' = max(W[0], smalldens)
 *   v'   = W[1..3]/rho'
 *   E'   = max(W[4]/rho', smalle)
 *   e'   = max(E' - 0.5*(vx'^2+vy'^2+vz'^2), smalle)
 *   s[i] = (rho', vx', vy', vz', E', e')
 *
 * Byte offsets from rcx = &flux[i]:
 *   flux[i][k]   : 0, 8, 16, 24, 32
 *   flux[i+1][k] : 40, 48, 56, 64, 72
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

	/* xmm0 = -(dt/dx) */
	mulsd	.Lnegone(%rip), %xmm0		/* -dt */
	divsd	%xmm1, %xmm0			/* -(dt/dx) */

	.p2align 4
.Lloop:
	/* ============ W[1] : x-momentum (state off 8) ============ */
	movsd	48(%rcx), %xmm7			/* flux[i+1][1] */
	subsd	8(%rcx), %xmm7			/* dF1 */
	mulsd	%xmm0, %xmm7			/* (-(dt/dx))*dF1 */
	mulsd	%xmm4, %xmm7			/* c3 * (...) */

	movsd	8(%rsi), %xmm8			/* vx0 */
	mulsd	(%rsi), %xmm8			/* rho0*vx0 */
	mulsd	%xmm2, %xmm8			/* c1*U0[1] */

	movsd	8(%rdx), %xmm9			/* vx */
	mulsd	(%rdx), %xmm9			/* rho*vx */
	mulsd	%xmm3, %xmm9			/* c2*Us[1] */

	addsd	%xmm9, %xmm8
	addsd	%xmm7, %xmm8			/* W[1] */
	movapd	%xmm8, %xmm11

	/* ============ W[2] : y-momentum (state off 16) ============ */
	movsd	56(%rcx), %xmm7			/* flux[i+1][2] */
	subsd	16(%rcx), %xmm7			/* dF2 */
	mulsd	%xmm0, %xmm7
	mulsd	%xmm4, %xmm7

	movsd	16(%rsi), %xmm8			/* vy0 */
	mulsd	(%rsi), %xmm8
	mulsd	%xmm2, %xmm8

	movsd	16(%rdx), %xmm9			/* vy */
	mulsd	(%rdx), %xmm9
	mulsd	%xmm3, %xmm9

	addsd	%xmm9, %xmm8
	addsd	%xmm7, %xmm8			/* W[2] */
	movapd	%xmm8, %xmm12

	/* ============ W[3] : z-momentum (state off 24) ============ */
	movsd	64(%rcx), %xmm7			/* flux[i+1][3] */
	subsd	24(%rcx), %xmm7			/* dF3 */
	mulsd	%xmm0, %xmm7
	mulsd	%xmm4, %xmm7

	movsd	24(%rsi), %xmm8			/* vz0 */
	mulsd	(%rsi), %xmm8
	mulsd	%xmm2, %xmm8

	movsd	24(%rdx), %xmm9			/* vz */
	mulsd	(%rdx), %xmm9
	mulsd	%xmm3, %xmm9

	addsd	%xmm9, %xmm8
	addsd	%xmm7, %xmm8			/* W[3] */
	movapd	%xmm8, %xmm13

	/* ============ W[4] : energy (state off 32) ============ */
	movsd	72(%rcx), %xmm7			/* flux[i+1][4] */
	subsd	32(%rcx), %xmm7			/* dF4 */
	mulsd	%xmm0, %xmm7
	mulsd	%xmm4, %xmm7

	movsd	32(%rsi), %xmm8			/* E0 */
	mulsd	(%rsi), %xmm8			/* rho0*E0 */
	mulsd	%xmm2, %xmm8

	movsd	32(%rdx), %xmm9			/* E */
	mulsd	(%rdx), %xmm9			/* rho*E */
	mulsd	%xmm3, %xmm9

	addsd	%xmm9, %xmm8
	addsd	%xmm7, %xmm8			/* W[4] */
	movapd	%xmm8, %xmm14

	/* ============ W[0] : mass (state off 0) ============ */
	movsd	40(%rcx), %xmm7			/* flux[i+1][0] */
	subsd	0(%rcx), %xmm7			/* dF0 */
	mulsd	%xmm0, %xmm7
	mulsd	%xmm4, %xmm7

	movsd	0(%rsi), %xmm8			/* rho0 */
	mulsd	%xmm2, %xmm8			/* c1*rho0 */

	movsd	0(%rdx), %xmm9			/* rho */
	mulsd	%xmm3, %xmm9			/* c2*rho */

	addsd	%xmm9, %xmm8
	addsd	%xmm7, %xmm8			/* W[0] */
	movapd	%xmm8, %xmm10

	/* ============ rho' = max(W[0], smalldens) ============ */
	movapd	%xmm10, %xmm8
	cmpltsd	%xmm5, %xmm8			/* mask = (W0 < smalldens) */
	movapd	%xmm10, %xmm9
	xorpd	%xmm5, %xmm9			/* W0 ^ smalldens */
	andpd	%xmm8, %xmm9
	xorpd	%xmm9, %xmm10			/* rho' */
	movsd	%xmm10, 0(%rdx)

	/* ============ vx' = W[1]/rho' ============ */
	movapd	%xmm11, %xmm8
	divsd	%xmm10, %xmm8
	movsd	%xmm8, 8(%rdx)
	mulsd	%xmm8, %xmm8			/* vx'^2 */
	movapd	%xmm8, %xmm15			/* sum = vx'^2 */

	/* ============ vy' = W[2]/rho' ============ */
	movapd	%xmm12, %xmm8
	divsd	%xmm10, %xmm8
	movsd	%xmm8, 16(%rdx)
	mulsd	%xmm8, %xmm8			/* vy'^2 */
	addsd	%xmm8, %xmm15

	/* ============ vz' = W[3]/rho' ============ */
	movapd	%xmm13, %xmm8
	divsd	%xmm10, %xmm8
	movsd	%xmm8, 24(%rdx)
	mulsd	%xmm8, %xmm8			/* vz'^2 */
	addsd	%xmm8, %xmm15			/* sum = vx'^2+vy'^2+vz'^2 */

	/* ============ E' = max(W[4]/rho', smalle) ============ */
	movapd	%xmm14, %xmm8
	divsd	%xmm10, %xmm8			/* W4/rho' */
	movapd	%xmm8, %xmm9
	cmpltsd	%xmm6, %xmm9			/* mask */
	movapd	%xmm8, %xmm7
	xorpd	%xmm6, %xmm7
	andpd	%xmm9, %xmm7
	xorpd	%xmm7, %xmm8			/* E' */
	movsd	%xmm8, 32(%rdx)

	/* ============ e' = max(E' - 0.5*sum, smalle) ============ */
	mulsd	.Lhalf(%rip), %xmm15		/* 0.5*sum */
	subsd	%xmm15, %xmm8			/* E' - 0.5*sum */
	movapd	%xmm8, %xmm9
	cmpltsd	%xmm6, %xmm9			/* mask */
	movapd	%xmm8, %xmm7
	xorpd	%xmm6, %xmm7
	andpd	%xmm9, %xmm7
	xorpd	%xmm7, %xmm8			/* e' */
	movsd	%xmm8, 40(%rdx)

	/* ============ next cell ============ */
	addq	$48, %rsi			/* s0   += 6 doubles */
	addq	$48, %rdx			/* s    += 6 doubles */
	addq	$40, %rcx			/* flux += 5 doubles */
	decq	%rdi
	jnz	.Lloop

.Ldone:
	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section	.note.GNU-stack,"",@progbits
