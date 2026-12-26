/* call-id: 363461 */
	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
	.p2align 4

/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                      const double *flux, double dt, double dx,
 *                      double c1, double c2, double c3,
 *                      double smalldens, double smalle)
 *
 * Integer args: n=rdi, s0=rsi, s=rdx, flux=rcx
 * FP args:      dt=xmm0, dx=xmm1, c1=xmm2, c2=xmm3, c3=xmm4,
 *               smalldens=xmm5, smalle=xmm6
 *
 * Stable (loop-invariant) registers used during the loop:
 *   xmm8  = c1
 *   xmm9  = c2
 *   xmm10 = theta = c3*dt
 *   xmm11 = dx
 *   xmm12 = smalldens
 *   xmm13 = smalle
 *   xmm15 = 0.5
 *
 * Per-cell layout:
 *   s0 cell (48 bytes): rho0=+0, vx0=+8, vy0=+16, vz0=+24, q0=+32, e0=+40 (unused)
 *   s  cell (48 bytes): rhos=+0, vxs=+8, vys=+16, vzs=+24, qs=+32, es=+40 (unused, overwritten)
 *   flux face (40 bytes): mass=+0, px=+8, py=+16, pz=+24, energy=+32
 */
spark_rkupdate:
	movsd	%xmm2, %xmm8            /* c1 */
	movsd	%xmm3, %xmm9            /* c2 */
	movsd	%xmm1, %xmm11           /* dx */
	movsd	%xmm5, %xmm12           /* smalldens */
	movsd	%xmm6, %xmm13           /* smalle */
	mulsd	%xmm0, %xmm4            /* theta = c3*dt */
	movsd	%xmm4, %xmm10
	movsd	half(%rip), %xmm15      /* 0.5 */

.Lloop:
	/* ---- component 0: mass ---- */
	movsd	(%rsi), %xmm0           /* rho0 */
	mulsd	%xmm8, %xmm0            /* c1*rho0 */
	movsd	(%rdx), %xmm2           /* rhos */
	mulsd	%xmm9, %xmm2            /* c2*rhos */
	addsd	%xmm2, %xmm0
	movsd	40(%rcx), %xmm2         /* fp0 */
	subsd	(%rcx), %xmm2           /* fp0-fm0 */
	divsd	%xmm11, %xmm2           /* DF0 */
	mulsd	%xmm10, %xmm2           /* theta*DF0 */
	subsd	%xmm2, %xmm0            /* U_0 */
	maxsd	%xmm12, %xmm0           /* rho+ */
	movsd	%xmm0, %xmm4            /* save rho+ */

	/* ---- component 1: x-momentum ---- */
	movsd	(%rsi), %xmm0
	mulsd	8(%rsi), %xmm0          /* rho0*vx0 */
	mulsd	%xmm8, %xmm0
	movsd	(%rdx), %xmm2
	mulsd	8(%rdx), %xmm2          /* rhos*vxs */
	mulsd	%xmm9, %xmm2
	addsd	%xmm2, %xmm0
	movsd	48(%rcx), %xmm2         /* fp1 (40+8) */
	subsd	8(%rcx), %xmm2
	divsd	%xmm11, %xmm2
	mulsd	%xmm10, %xmm2
	subsd	%xmm2, %xmm0            /* U_1 */
	divsd	%xmm4, %xmm0            /* ux+ */
	movsd	%xmm0, %xmm5

	/* ---- component 2: y-momentum ---- */
	movsd	(%rsi), %xmm0
	mulsd	16(%rsi), %xmm0
	mulsd	%xmm8, %xmm0
	movsd	(%rdx), %xmm2
	mulsd	16(%rdx), %xmm2
	mulsd	%xmm9, %xmm2
	addsd	%xmm2, %xmm0
	movsd	56(%rcx), %xmm2         /* fp2 (40+16) */
	subsd	16(%rcx), %xmm2
	divsd	%xmm11, %xmm2
	mulsd	%xmm10, %xmm2
	subsd	%xmm2, %xmm0            /* U_2 */
	divsd	%xmm4, %xmm0            /* uy+ */
	movsd	%xmm0, %xmm6

	/* ---- component 3: z-momentum ---- */
	movsd	(%rsi), %xmm0
	mulsd	24(%rsi), %xmm0
	mulsd	%xmm8, %xmm0
	movsd	(%rdx), %xmm2
	mulsd	24(%rdx), %xmm2
	mulsd	%xmm9, %xmm2
	addsd	%xmm2, %xmm0
	movsd	64(%rcx), %xmm2         /* fp3 (40+24) */
	subsd	24(%rcx), %xmm2
	divsd	%xmm11, %xmm2
	mulsd	%xmm10, %xmm2
	subsd	%xmm2, %xmm0            /* U_3 */
	divsd	%xmm4, %xmm0            /* uz+ */
	movsd	%xmm0, %xmm7

	/* ---- component 4: energy ---- */
	movsd	(%rsi), %xmm0
	mulsd	32(%rsi), %xmm0         /* rho0*q0 */
	mulsd	%xmm8, %xmm0
	movsd	(%rdx), %xmm2
	mulsd	32(%rdx), %xmm2         /* rhos*qs */
	mulsd	%xmm9, %xmm2
	addsd	%xmm2, %xmm0
	movsd	72(%rcx), %xmm2         /* fp4 (40+32) */
	subsd	32(%rcx), %xmm2
	divsd	%xmm11, %xmm2
	mulsd	%xmm10, %xmm2
	subsd	%xmm2, %xmm0            /* U_4 */
	divsd	%xmm4, %xmm0            /* q~ */
	maxsd	%xmm13, %xmm0           /* q+ */
	movsd	%xmm0, %xmm1            /* save q+ */

	/* ---- k+ = 0.5*(ux^2+uy^2+uz^2) ---- */
	movsd	%xmm5, %xmm0
	mulsd	%xmm5, %xmm0
	movsd	%xmm6, %xmm2
	mulsd	%xmm6, %xmm2
	addsd	%xmm2, %xmm0
	movsd	%xmm7, %xmm2
	mulsd	%xmm7, %xmm2
	addsd	%xmm2, %xmm0
	mulsd	%xmm15, %xmm0           /* k+ */

	/* ---- e+ = max(smalle, q+ - k+) ---- */
	movsd	%xmm1, %xmm2
	subsd	%xmm0, %xmm2
	maxsd	%xmm13, %xmm2

	/* ---- store results into s[i] ---- */
	movsd	%xmm4, (%rdx)
	movsd	%xmm5, 8(%rdx)
	movsd	%xmm6, 16(%rdx)
	movsd	%xmm7, 24(%rdx)
	movsd	%xmm1, 32(%rdx)
	movsd	%xmm2, 40(%rdx)

	add	$48, %rsi
	add	$48, %rdx
	add	$40, %rcx
	dec	%rdi
	jnz	.Lloop

	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section .rodata
	.align 8
half:
	.double 0.5
