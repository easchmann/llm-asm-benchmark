	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function

/* void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * System V ABI:
 *   rdi = n, rsi = s0, rdx = s, rcx = flux
 *   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 *   xmm5 = smalldens, xmm6 = smalle
 *
 * Per cell i (s0/s stride 48 bytes, flux face stride 40 bytes):
 *   W[k] = c1*U0[k] + c2*Us[k] + c3*(-(dt/dx)*(flux[i+1][k] - flux[i][k]))
 * Only SSE2 instructions are used.
 */
spark_rkupdate:
	divsd	%xmm1, %xmm0		/* dt/dx */
	movsd	.Lnegzero(%rip), %xmm8
	xorpd	%xmm0, %xmm8		/* xmm8 = -(dt/dx), exact unary minus */
	movsd	.Lhalf(%rip), %xmm7	/* xmm7 = 0.5 */
	xorl	%eax, %eax		/* byte offset into s0/s  = 48*i */
	xorl	%r8d, %r8d		/* byte offset into flux  = 40*i */

	.p2align 4
.Lcell:
	/* load s0[i], build c1*U0[k]  (U0 = rho0 * (1, vx0, vy0, vz0, E0)) */
	movsd	(%rsi,%rax), %xmm9	/* rho0 */
	movsd	8(%rsi,%rax), %xmm10
	mulsd	%xmm9, %xmm10		/* rho0*vx0 */
	mulsd	%xmm2, %xmm10		/* c1*U0[1] */
	movsd	16(%rsi,%rax), %xmm11
	mulsd	%xmm9, %xmm11
	mulsd	%xmm2, %xmm11		/* c1*U0[2] */
	movsd	24(%rsi,%rax), %xmm12
	mulsd	%xmm9, %xmm12
	mulsd	%xmm2, %xmm12		/* c1*U0[3] */
	movsd	32(%rsi,%rax), %xmm13
	mulsd	%xmm9, %xmm13
	mulsd	%xmm2, %xmm13		/* c1*U0[4] */
	mulsd	%xmm2, %xmm9		/* c1*U0[0] = c1*rho0 */

	movsd	(%rdx,%rax), %xmm14	/* rho (density of s[i]) */

	/* W[0] and rho prime */
	movsd	%xmm14, %xmm1
	mulsd	%xmm3, %xmm1		/* c2*Us[0] = c2*rho */
	addsd	%xmm1, %xmm9
	movsd	40(%rcx,%r8), %xmm1	/* fR[0] */
	subsd	(%rcx,%r8), %xmm1	/* fR[0] - fL[0] */
	mulsd	%xmm8, %xmm1		/* -(dt/dx)*diff */
	mulsd	%xmm4, %xmm1		/* * c3 */
	addsd	%xmm1, %xmm9		/* W[0] */
	maxsd	%xmm5, %xmm9		/* rho' = max(W[0], smalldens) */

	/* W[1] -> vx' */
	movsd	8(%rdx,%rax), %xmm1	/* vx */
	mulsd	%xmm14, %xmm1		/* rho*vx */
	mulsd	%xmm3, %xmm1		/* c2*Us[1] */
	addsd	%xmm1, %xmm10
	movsd	48(%rcx,%r8), %xmm1	/* fR[1] */
	subsd	8(%rcx,%r8), %xmm1
	mulsd	%xmm8, %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm10		/* W[1] */
	divsd	%xmm9, %xmm10		/* vx' = W[1]/rho' */

	/* W[2] -> vy' */
	movsd	16(%rdx,%rax), %xmm1
	mulsd	%xmm14, %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm11
	movsd	56(%rcx,%r8), %xmm1	/* fR[2] */
	subsd	16(%rcx,%r8), %xmm1
	mulsd	%xmm8, %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm11		/* W[2] */
	divsd	%xmm9, %xmm11		/* vy' */

	/* W[3] -> vz' */
	movsd	24(%rdx,%rax), %xmm1
	mulsd	%xmm14, %xmm1
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm12
	movsd	64(%rcx,%r8), %xmm1	/* fR[3] */
	subsd	24(%rcx,%r8), %xmm1
	mulsd	%xmm8, %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm12		/* W[3] */
	divsd	%xmm9, %xmm12		/* vz' */

	/* W[4] -> E' */
	movsd	32(%rdx,%rax), %xmm1	/* E */
	mulsd	%xmm14, %xmm1
	mulsd	%xmm3, %xmm1		/* c2*Us[4] */
	addsd	%xmm1, %xmm13
	movsd	72(%rcx,%r8), %xmm1	/* fR[4] */
	subsd	32(%rcx,%r8), %xmm1
	mulsd	%xmm8, %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm13		/* W[4] */
	divsd	%xmm9, %xmm13
	maxsd	%xmm6, %xmm13		/* E' = max(W[4]/rho', smalle) */

	/* e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle) */
	movsd	%xmm10, %xmm0
	mulsd	%xmm10, %xmm0		/* vx'^2 */
	movsd	%xmm11, %xmm1
	mulsd	%xmm11, %xmm1		/* vy'^2 */
	addsd	%xmm1, %xmm0
	movsd	%xmm12, %xmm1
	mulsd	%xmm12, %xmm1		/* vz'^2 */
	addsd	%xmm1, %xmm0		/* vx'^2 + vy'^2 + vz'^2 */
	mulsd	%xmm7, %xmm0		/* 0.5 * sum */
	movsd	%xmm13, %xmm1
	subsd	%xmm0, %xmm1		/* E' - 0.5*sum */
	maxsd	%xmm6, %xmm1		/* e' */

	/* store updated state of cell i */
	movsd	%xmm9,  (%rdx,%rax)	/* density */
	movsd	%xmm10, 8(%rdx,%rax)	/* x-velocity */
	movsd	%xmm11, 16(%rdx,%rax)	/* y-velocity */
	movsd	%xmm12, 24(%rdx,%rax)	/* z-velocity */
	movsd	%xmm13, 32(%rdx,%rax)	/* total energy per unit mass */
	movsd	%xmm1,  40(%rdx,%rax)	/* internal energy per unit mass */

	addq	$48, %rax
	addq	$40, %r8
	decq	%rdi
	jne	.Lcell
	ret

	.size	spark_rkupdate, .-spark_rkupdate

	.section .rodata
	.p2align 3
.Lhalf:
	.double	0.5
.Lnegzero:
	.double	-0.0
