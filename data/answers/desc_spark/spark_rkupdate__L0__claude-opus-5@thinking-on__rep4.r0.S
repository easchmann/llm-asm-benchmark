	.section .rodata
	.p2align 3
.LC_half:
	.quad	0x3fe0000000000000	/* 0.5 */

	.text
	.p2align 4
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function

/* void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
 *                     double dt, double dx, double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * rdi = n, rsi = s0, rdx = s, rcx = flux
 * xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
 * xmm5 = smalldens, xmm6 = smalle
 */
spark_rkupdate:
	testq	%rdi, %rdi
	jle	.Ldone

	vdivsd	%xmm1, %xmm0, %xmm7		/* r = dt / dx                  */
	vbroadcastsd %xmm2, %ymm8		/* c1 x4                        */
	vbroadcastsd %xmm3, %ymm9		/* c2 x4                        */
	vbroadcastsd %xmm4, %ymm10		/* c3 x4                        */
	vbroadcastsd %xmm7, %ymm11		/* r  x4                        */
	vmovsd	.LC_half(%rip), %xmm12		/* 0.5                          */

	.p2align 4
.Lloop:
	/* ---- loads of the two densities ---- */
	vmovsd	(%rsi), %xmm0			/* a[DENS]                      */
	vmovsd	(%rdx), %xmm1			/* b[DENS]                      */
	vbroadcastsd %xmm0, %ymm13
	vbroadcastsd %xmm1, %ymm14

	/* ---- components 1..4 (VELX,VELY,VELZ,ENER) ---- */
	vmulpd	8(%rsi), %ymm13, %ymm13		/* u0[1..4] = a[DENS]*a[1..4]   */
	vmulpd	8(%rdx), %ymm14, %ymm14		/* us[1..4] = b[DENS]*b[1..4]   */

	vmovupd	8(%rcx), %ymm15			/* fl[1..4]                     */
	vsubpd	48(%rcx), %ymm15, %ymm15	/* fl - fr  == -(fr - fl)       */
	vmulpd	%ymm11, %ymm15, %ymm15		/* r * (fl - fr)                */
	vmulpd	%ymm10, %ymm15, %ymm15		/* c3 * -(r*(fr - fl))          */

	vmulpd	%ymm8, %ymm13, %ymm13		/* c1*u0                        */
	vmulpd	%ymm9, %ymm14, %ymm14		/* c2*us                        */
	vaddpd	%ymm14, %ymm13, %ymm13		/* c1*u0 + c2*us                */
	vaddpd	%ymm15, %ymm13, %ymm13		/* u[1..4]                      */

	/* ---- component 0 (DENS) ---- */
	vmulsd	%xmm2, %xmm0, %xmm0		/* c1 * u0[0]                   */
	vmulsd	%xmm3, %xmm1, %xmm1		/* c2 * us[0]                   */
	vaddsd	%xmm1, %xmm0, %xmm0
	vmovsd	(%rcx), %xmm1			/* fl[0]                        */
	vsubsd	40(%rcx), %xmm1, %xmm1		/* fl[0] - fr[0]                */
	vmulsd	%xmm7, %xmm1, %xmm1		/* r * (...)                    */
	vmulsd	%xmm4, %xmm1, %xmm1		/* c3 * -(r*(fr[0]-fl[0]))      */
	vaddsd	%xmm1, %xmm0, %xmm0		/* u[0]                         */

	vmaxsd	%xmm5, %xmm0, %xmm0		/* rho = u[0]>smalldens?u[0]:sd */
	vmovsd	%xmm0, (%rdx)			/* b[DENS] = rho                */

	/* ---- divide by rho ---- */
	vbroadcastsd %xmm0, %ymm1
	vdivpd	%ymm1, %ymm13, %ymm13		/* [vx, vy, vz, e]              */

	/* ---- clamp e, then store b[1..4] ---- */
	vextractf128 $1, %ymm13, %xmm14		/* [vz, e]                      */
	vunpckhpd %xmm14, %xmm14, %xmm15	/* xmm15[0] = e                 */
	vmaxsd	%xmm15, %xmm6, %xmm15		/* e = smalle>e ? smalle : e    */
	vunpcklpd %xmm15, %xmm14, %xmm14	/* [vz, e_clamped]              */
	vinsertf128 $1, %xmm14, %ymm13, %ymm13
	vmovupd	%ymm13, 8(%rdx)			/* b[VELX..ENER]                */

	/* ---- internal energy ---- */
	vunpckhpd %xmm13, %xmm13, %xmm0		/* vy                           */
	vmulsd	%xmm13, %xmm13, %xmm1		/* vx*vx                        */
	vmulsd	%xmm0, %xmm0, %xmm0		/* vy*vy                        */
	vaddsd	%xmm0, %xmm1, %xmm1		/* vx*vx + vy*vy                */
	vmulsd	%xmm14, %xmm14, %xmm0		/* vz*vz                        */
	vaddsd	%xmm0, %xmm1, %xmm1		/* + vz*vz                      */
	vmulsd	%xmm12, %xmm1, %xmm1		/* 0.5 * (...)                  */
	vsubsd	%xmm1, %xmm15, %xmm1		/* ei = e - 0.5*(...)           */
	vmaxsd	%xmm1, %xmm6, %xmm1		/* smalle>ei ? smalle : ei      */
	vmovsd	%xmm1, 40(%rdx)			/* b[EINT]                      */

	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jne	.Lloop

	vzeroupper
.Ldone:
	ret
	.size	spark_rkupdate, .-spark_rkupdate
	.section .note.GNU-stack,"",@progbits
