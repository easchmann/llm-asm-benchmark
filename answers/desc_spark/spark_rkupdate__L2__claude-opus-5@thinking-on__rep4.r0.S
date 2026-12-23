/* spark_rkupdate: Runge-Kutta stage update
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * n    -> rdi
 * s0   -> rsi
 * s    -> rdx
 * flux -> rcx
 * dt   -> xmm0, dx -> xmm1, c1 -> xmm2, c2 -> xmm3, c3 -> xmm4,
 * smalldens -> xmm5, smalle -> xmm6
 *
 * Layout: s0/s : 6 doubles per cell (dens, vx, vy, vz, etot, eint)
 *         flux : 5 doubles per face (mass, mx, my, mz, energy), n+1 faces
 */

	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
	.align	16
spark_rkupdate:
	testq	%rdi, %rdi
	jle	.Lret

	/* ---- set up loop-invariant quantities ---- */
	vmulsd	%xmm0, %xmm4, %xmm7		/* theta = c3 * dt            */
	vbroadcastsd %xmm7, %ymm10		/* ymm10 = theta  (x4)        */
	vbroadcastsd %xmm1, %ymm11		/* ymm11 = dx     (x4)        */
	vbroadcastsd %xmm2, %ymm8		/* ymm8  = a = c1 (x4)        */
	vbroadcastsd %xmm3, %ymm9		/* ymm9  = b = c2 (x4)        */
	vbroadcastsd .Lone(%rip), %ymm12	/* ymm12 = 1.0    (x4)        */
	vmovapd	%xmm5, %xmm13			/* xmm13 = smalldens          */
	vmovapd	%xmm6, %xmm14			/* xmm14 = smalle             */
	vmovsd	.Lhalf(%rip), %xmm15		/* xmm15 = 0.5                */

	.align	16
.Lloop:
	/* ---- flux divergence terms: theta * (F+ - F-)/dx ---- */
	vmovupd	40(%rcx), %ymm0			/* F+ comps 0..3              */
	vsubpd	(%rcx), %ymm0, %ymm0		/* F+ - F-                    */
	vdivpd	%ymm11, %ymm0, %ymm0		/* DF = (F+-F-)/dx            */
	vmulpd	%ymm10, %ymm0, %ymm0		/* theta*DF  (comps 0..3)     */
	vmovsd	72(%rcx), %xmm1			/* F+ energy                  */
	vsubsd	32(%rcx), %xmm1, %xmm1		/* F+_E - F-_E                */
	vdivsd	%xmm11, %xmm1, %xmm1
	vmulsd	%xmm10, %xmm1, %xmm1		/* theta*DF_E                 */

	/* ---- conservative vector from s0 ---- */
	vbroadcastsd (%rsi), %ymm3		/* rho0 (x4)                  */
	vmovsd	32(%rsi), %xmm4			/* q0                         */
	vmulsd	%xmm3, %xmm4, %xmm4		/* E0 = rho0*q0               */
	vblendpd $1, %ymm12, %ymm3, %ymm3	/* (1, rho0, rho0, rho0)      */
	vmovupd	(%rsi), %ymm2			/* (rho0, vx0, vy0, vz0)      */
	vmulpd	%ymm3, %ymm2, %ymm2		/* U0 = (rho0, m0x,m0y,m0z)   */

	/* ---- conservative vector from s ---- */
	vbroadcastsd (%rdx), %ymm5		/* rhos (x4)                  */
	vmovsd	32(%rdx), %xmm6			/* qs                         */
	vmulsd	%xmm5, %xmm6, %xmm6		/* Es = rhos*qs               */
	vblendpd $1, %ymm12, %ymm5, %ymm5	/* (1, rhos, rhos, rhos)      */
	vmovupd	(%rdx), %ymm7			/* (rhos, vxs, vys, vzs)      */
	vmulpd	%ymm5, %ymm7, %ymm7		/* Us = (rhos, msx,msy,msz)   */

	/* ---- U = a*U0 + b*Us - theta*DF ---- */
	vmulpd	%ymm8, %ymm2, %ymm2
	vmulpd	%ymm9, %ymm7, %ymm7
	vaddpd	%ymm7, %ymm2, %ymm2
	vsubpd	%ymm0, %ymm2, %ymm2		/* (rho~, mx~, my~, mz~)      */
	vmulsd	%xmm8, %xmm4, %xmm4
	vmulsd	%xmm9, %xmm6, %xmm6
	vaddsd	%xmm6, %xmm4, %xmm4
	vsubsd	%xmm1, %xmm4, %xmm4		/* E~                         */

	/* ---- rho+ = max(rho~, smalldens) ---- */
	vmaxsd	%xmm13, %xmm2, %xmm3		/* rho+                       */

	/* ---- divide momenta and energy by rho+ ---- */
	vblendpd $1, %ymm4, %ymm2, %ymm5	/* (E~, mx~, my~, mz~)        */
	vbroadcastsd %xmm3, %ymm6		/* rho+ (x4)                  */
	vdivpd	%ymm6, %ymm5, %ymm5		/* (E~/rho+, ux, uy, uz)      */

	/* ---- q+ = max(smalle, E~/rho+) ---- */
	vmaxsd	%xmm14, %xmm5, %xmm0		/* q+                         */

	/* ---- store (rho+, ux, uy, uz) ---- */
	vblendpd $1, %ymm3, %ymm5, %ymm1
	vmovupd	%ymm1, (%rdx)

	/* ---- k+ = 0.5*(ux^2 + uy^2 + uz^2) ---- */
	vextractf128 $1, %ymm5, %xmm7		/* (uy, uz)                   */
	vunpckhpd %xmm5, %xmm5, %xmm2		/* (ux, ux)                   */
	vmulsd	%xmm2, %xmm2, %xmm2		/* ux^2                       */
	vmulsd	%xmm7, %xmm7, %xmm6		/* uy^2                       */
	vaddsd	%xmm6, %xmm2, %xmm2		/* ux^2+uy^2                  */
	vunpckhpd %xmm7, %xmm7, %xmm7		/* (uz, uz)                   */
	vmulsd	%xmm7, %xmm7, %xmm7		/* uz^2                       */
	vaddsd	%xmm7, %xmm2, %xmm2		/* |u|^2                      */
	vmulsd	%xmm15, %xmm2, %xmm2		/* k+                         */

	/* ---- e+ = max(smalle, q+ - k+) ---- */
	vsubsd	%xmm2, %xmm0, %xmm2
	vmaxsd	%xmm14, %xmm2, %xmm2		/* e+                         */

	/* ---- store (q+, e+) ---- */
	vunpcklpd %xmm2, %xmm0, %xmm0
	vmovupd	%xmm0, 32(%rdx)

	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jne	.Lloop

	vzeroupper
.Lret:
	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section .rodata
	.align	8
.Lone:
	.double	1.0
.Lhalf:
	.double	0.5

	.section .note.GNU-stack,"",@progbits
