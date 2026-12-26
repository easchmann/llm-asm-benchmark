/* spark_rkupdate: RK update for a 1-D sweep of 6-component hydro states.
 *
 *   void spark_rkupdate(long n, const double *s0, double *s,
 *                       const double *flux, double dt, double dx,
 *                       double c1, double c2, double c3,
 *                       double smalldens, double smalle);
 *
 * Integer args:  rdi = n, rsi = s0, rdx = s, rcx = flux
 * Double args:   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2,
 *                xmm4 = c3, xmm5 = smalldens, xmm6 = smalle
 *
 * Layout: state cell stride = 6 doubles (48 B), flux face stride = 5 doubles (40 B).
 *
 * Per cell, with a = c1*rho0, b = c2*rho:
 *     W[0]   = a + b              + c3*(ndtdx*(F[i+1][0]-F[i][0]))
 *     W[1:5] = a*s0[1:5] + b*s[1:5] + c3*(ndtdx*(F[i+1][1:5]-F[i][1:5]))
 * where ndtdx = -(dt/dx).  Components 1..4 are handled four-at-a-time
 * in a 256-bit lane; component 0 (density) is done scalar because it is
 * needed first (it provides the divisor for the remaining components).
 */

	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
	.align	16
spark_rkupdate:
	testq	%rdi, %rdi
	jle	.Lret

	/* ndtdx = -(dt/dx) */
	vdivsd	%xmm1, %xmm0, %xmm0		/* dt/dx                   */
	vmovsd	.LCsign(%rip), %xmm15
	vxorpd	%xmm15, %xmm0, %xmm0		/* flip sign bit           */

	vbroadcastsd %xmm0, %ymm13		/* ymm13 = ndtdx           */
	vbroadcastsd %xmm2, %ymm7		/* ymm7  = c1              */
	vbroadcastsd %xmm3, %ymm8		/* ymm8  = c2              */
	vbroadcastsd %xmm4, %ymm9		/* ymm9  = c3              */
	vbroadcastsd %xmm6, %ymm11		/* ymm11 = smalle          */
	vmovsd	.LChalf(%rip), %xmm14		/* xmm14 = 0.5             */
	/* xmm5 keeps smalldens */

	.align	16
.Lloop:
	/* ---- component 0: density ---- */
	vmovsd	(%rsi), %xmm1			/* rho0                    */
	vmovsd	(%rdx), %xmm2			/* rho                     */
	vmulsd	%xmm7, %xmm1, %xmm1		/* a = c1*rho0             */
	vmulsd	%xmm8, %xmm2, %xmm2		/* b = c2*rho              */

	vmovsd	40(%rcx), %xmm3			/* F[i+1][0]               */
	vsubsd	(%rcx), %xmm3, %xmm3		/* dF0                     */
	vmulsd	%xmm13, %xmm3, %xmm3		/* ndtdx*dF0               */
	vmulsd	%xmm9, %xmm3, %xmm3		/* c3*(ndtdx*dF0)          */

	vaddsd	%xmm2, %xmm1, %xmm0		/* a + b                   */
	vaddsd	%xmm3, %xmm0, %xmm0		/* W0                      */
	vmaxsd	%xmm5, %xmm0, %xmm0		/* rho' = max(W0,smalldens)*/
	vmovsd	%xmm0, (%rdx)			/* store rho'              */
	vbroadcastsd %xmm0, %ymm10		/* rho' in all lanes       */

	/* ---- components 1..4: momenta + total energy ---- */
	vbroadcastsd %xmm1, %ymm1		/* a                       */
	vbroadcastsd %xmm2, %ymm2		/* b                       */

	vmovupd	8(%rsi), %ymm3			/* s0[1..4]                */
	vmovupd	8(%rdx), %ymm4			/* s [1..4]                */
	vmulpd	%ymm1, %ymm3, %ymm3		/* a*s0[1..4]              */
	vmulpd	%ymm2, %ymm4, %ymm4		/* b*s [1..4]              */
	vaddpd	%ymm4, %ymm3, %ymm3

	vmovupd	48(%rcx), %ymm4			/* F[i+1][1..4]            */
	vmovupd	8(%rcx), %ymm6			/* F[i]  [1..4]            */
	vsubpd	%ymm6, %ymm4, %ymm4		/* dF[1..4]                */
	vmulpd	%ymm13, %ymm4, %ymm4		/* ndtdx*dF                */
	vmulpd	%ymm9, %ymm4, %ymm4		/* c3*(ndtdx*dF)           */
	vaddpd	%ymm4, %ymm3, %ymm3		/* W[1..4]                 */

	vdivpd	%ymm10, %ymm3, %ymm3		/* (vx,vy,vz,E) = W/rho'   */
	vmaxpd	%ymm11, %ymm3, %ymm4		/* clamped copy            */
	vblendpd $8, %ymm4, %ymm3, %ymm3	/* clamp only E to smalle  */
	vmovupd	%ymm3, 8(%rdx)			/* store vx,vy,vz,E'       */

	/* ---- internal energy ---- */
	vmulpd	%ymm3, %ymm3, %ymm4		/* (vx^2,vy^2,vz^2,E'^2)   */
	vextractf128 $1, %ymm4, %xmm6		/* (vz^2, E'^2)            */
	vhaddpd	%xmm4, %xmm4, %xmm4		/* vx^2+vy^2               */
	vaddsd	%xmm6, %xmm4, %xmm4		/* + vz^2                  */
	vmulsd	%xmm14, %xmm4, %xmm4		/* 0.5*ke                  */

	vextractf128 $1, %ymm3, %xmm6		/* (vz, E')                */
	vunpckhpd %xmm6, %xmm6, %xmm6		/* E'                      */
	vsubsd	%xmm4, %xmm6, %xmm6		/* E' - 0.5*ke             */
	vmaxsd	%xmm11, %xmm6, %xmm6		/* e' = max(..., smalle)   */
	vmovsd	%xmm6, 40(%rdx)

	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jnz	.Lloop

	vzeroupper
.Lret:
	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section .rodata
	.align	16
.LChalf:
	.double	0.5
.LCsign:
	.quad	0x8000000000000000

	.section .note.GNU-stack,"",@progbits
