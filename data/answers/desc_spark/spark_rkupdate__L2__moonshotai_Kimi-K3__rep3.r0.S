/* void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * Arguments (System V AMD64):
 *   rdi  = n
 *   rsi  = s0
 *   rdx  = s
 *   rcx  = flux
 *   xmm0 = dt
 *   xmm1 = dx
 *   xmm2 = c1 (a)
 *   xmm3 = c2 (b)
 *   xmm4 = c3 (c)
 *   xmm5 = smalldens (rho_min)
 *   xmm6 = smalle    (e_min)
 *
 * Per cell i the state layout is 6 doubles:
 *   0:rho  8:vx  16:vy  24:vz  32:q(total E/m)  40:e(internal E/m)
 * Per face f the flux layout is 5 doubles:
 *   0:mass  8:x-mom  16:y-mom  24:z-mom  32:energy
 */

	.text
	.p2align	4
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
spark_rkupdate:
	mulsd	%xmm0, %xmm4		/* xmm4 = theta = c3*dt */
	movsd	.LChalf(%rip), %xmm7	/* xmm7 = 0.5 */

	movq	%rsi, %r8		/* r8  -> current s0 cell  */
	movq	%rdx, %r9		/* r9  -> current s cell   */
	movq	%rcx, %r10		/* r10 -> current flux face */
	movq	%rdi, %r11		/* r11 = cell counter */

	.p2align	4
.Lcell:
	/* rho0 = s0[6i], rhos = s[6i] (kept in xmm8/xmm9 for the whole cell) */
	movsd	0(%r8), %xmm8
	movsd	0(%r9), %xmm9

	/* ---- rho~ = a*rho0 + b*rhos + theta*(Fmass(i)-Fmass(i+1))/dx ---- */
	movapd	%xmm8, %xmm10
	mulsd	%xmm2, %xmm10		/* a*rho0 */
	movapd	%xmm9, %xmm13
	mulsd	%xmm3, %xmm13		/* b*rhos */
	addsd	%xmm13, %xmm10		/* a*rho0 + b*rhos */
	movsd	0(%r10), %xmm14		/* F-(mass) */
	movsd	40(%r10), %xmm15	/* F+(mass) */
	subsd	%xmm15, %xmm14		/* -DF*dx */
	divsd	%xmm1, %xmm14		/* -DF */
	mulsd	%xmm4, %xmm14		/* theta*(-DF) */
	addsd	%xmm14, %xmm10		/* xmm10 = rho~ */

	/* ---------------- mx~ ---------------- */
	movsd	8(%r8), %xmm11
	mulsd	%xmm8, %xmm11		/* rho0*vx0 */
	mulsd	%xmm2, %xmm11		/* a*(rho0*vx0) */
	movsd	8(%r9), %xmm13
	mulsd	%xmm9, %xmm13		/* rhos*vxs */
	mulsd	%xmm3, %xmm13		/* b*(rhos*vxs) */
	addsd	%xmm13, %xmm11
	movsd	8(%r10), %xmm14
	movsd	48(%r10), %xmm15
	subsd	%xmm15, %xmm14
	divsd	%xmm1, %xmm14
	mulsd	%xmm4, %xmm14
	addsd	%xmm14, %xmm11		/* xmm11 = mx~ */

	/* ---------------- my~ ---------------- */
	movsd	16(%r8), %xmm12
	mulsd	%xmm8, %xmm12
	mulsd	%xmm2, %xmm12
	movsd	16(%r9), %xmm13
	mulsd	%xmm9, %xmm13
	mulsd	%xmm3, %xmm13
	addsd	%xmm13, %xmm12
	movsd	16(%r10), %xmm14
	movsd	56(%r10), %xmm15
	subsd	%xmm15, %xmm14
	divsd	%xmm1, %xmm14
	mulsd	%xmm4, %xmm14
	addsd	%xmm14, %xmm12		/* xmm12 = my~ */

	/* ---------------- mz~ ---------------- */
	movsd	24(%r8), %xmm13
	mulsd	%xmm8, %xmm13
	mulsd	%xmm2, %xmm13
	movsd	24(%r9), %xmm14
	mulsd	%xmm9, %xmm14
	mulsd	%xmm3, %xmm14
	addsd	%xmm14, %xmm13
	movsd	24(%r10), %xmm14
	movsd	64(%r10), %xmm15
	subsd	%xmm15, %xmm14
	divsd	%xmm1, %xmm14
	mulsd	%xmm4, %xmm14
	addsd	%xmm14, %xmm13		/* xmm13 = mz~ */

	/* ---------------- E~ ---------------- */
	movsd	32(%r8), %xmm14
	mulsd	%xmm8, %xmm14		/* rho0*q0 */
	mulsd	%xmm2, %xmm14		/* a*(rho0*q0) */
	movsd	32(%r9), %xmm15
	mulsd	%xmm9, %xmm15		/* rhos*qs */
	mulsd	%xmm3, %xmm15		/* b*(rhos*qs) */
	addsd	%xmm15, %xmm14
	movsd	32(%r10), %xmm15
	movsd	72(%r10), %xmm0		/* dt no longer needed */
	subsd	%xmm0, %xmm15
	divsd	%xmm1, %xmm15
	mulsd	%xmm4, %xmm15
	addsd	%xmm15, %xmm14		/* xmm14 = E~ */

	/* ---------------- post-processing ---------------- */

	/* rho+ = max(rho~, rho_min) */
	maxsd	%xmm5, %xmm10		/* xmm10 = rho+ */

	/* u+ = m~/rho+ ; q+ = max(e_min, E~/rho+) */
	divsd	%xmm10, %xmm11		/* ux+ */
	divsd	%xmm10, %xmm12		/* uy+ */
	divsd	%xmm10, %xmm13		/* uz+ */
	divsd	%xmm10, %xmm14		/* E~/rho+ */
	maxsd	%xmm6, %xmm14		/* xmm14 = q+ */

	/* k+ = 0.5*(ux+^2 + uy+^2 + uz+^2) */
	movapd	%xmm11, %xmm15
	mulsd	%xmm11, %xmm15		/* ux^2 */
	movapd	%xmm12, %xmm0
	mulsd	%xmm12, %xmm0		/* uy^2 */
	addsd	%xmm0, %xmm15
	movapd	%xmm13, %xmm0
	mulsd	%xmm13, %xmm0		/* uz^2 */
	addsd	%xmm0, %xmm15
	mulsd	%xmm7, %xmm15		/* xmm15 = k+ */

	/* e+ = max(e_min, q+ - k+) */
	movapd	%xmm14, %xmm0
	subsd	%xmm15, %xmm0
	maxsd	%xmm6, %xmm0		/* xmm0 = e+ */

	/* store (rho+, ux+, uy+, uz+, q+, e+) into s cell */
	movsd	%xmm10, 0(%r9)
	movsd	%xmm11, 8(%r9)
	movsd	%xmm12, 16(%r9)
	movsd	%xmm13, 24(%r9)
	movsd	%xmm14, 32(%r9)
	movsd	%xmm0, 40(%r9)

	addq	$48, %r8		/* next s0 cell  (6 doubles) */
	addq	$48, %r9		/* next s cell   (6 doubles) */
	addq	$40, %r10		/* next flux face (5 doubles) */
	subq	$1, %r11
	jne	.Lcell

	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section	.rodata
	.p2align	3
.LChalf:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
