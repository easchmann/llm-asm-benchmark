/* spark_rkupdate: Runge-Kutta stage update
 *
 * void spark_rkupdate(long n,              // rdi
 *                     const double *s0,    // rsi
 *                     double *s,           // rdx
 *                     const double *flux,  // rcx
 *                     double dt,           // xmm0
 *                     double dx,           // xmm1
 *                     double c1,           // xmm2
 *                     double c2,           // xmm3
 *                     double c3,           // xmm4
 *                     double smalldens,    // xmm5
 *                     double smalle)       // xmm6
 *
 * Layout: 6 doubles per cell (rho, vx, vy, vz, q, e)
 *         5 doubles per face (mass, mx, my, mz, E)
 *
 * Per cell i:
 *   d_w    = (F[i+1]_w - F[i]_w) / dx
 *   U_w    = c1*U0_w + c2*Us_w - theta*d_w ,  theta = c3*dt
 *   rho+   = max(rho~, smalldens)
 *   u+     = m~ / rho+
 *   q+     = max(smalle, E~ / rho+)
 *   k+     = 0.5*|u+|^2
 *   e+     = max(smalle, q+ - k+)
 *
 * Note: the four doubles at s0[6i+1..6i+4] are (vx,vy,vz,q), and the four
 * doubles at flux[5f+1..5f+4] are (mx,my,mz,E), so one 256-bit unaligned
 * load each gives exactly the vector parts that scale with rho / theta.
 */

	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate,@function
	.align	16
spark_rkupdate:
	testq	%rdi, %rdi
	jle	.Ldone

	vmulsd	%xmm0, %xmm4, %xmm4		/* theta = c3*dt            */
	vbroadcastsd %xmm4, %ymm13		/* ymm13 = theta            */
	vbroadcastsd %xmm2, %ymm11		/* ymm11 = a = c1           */
	vbroadcastsd %xmm3, %ymm12		/* ymm12 = b = c2           */
	vbroadcastsd %xmm1, %ymm10		/* ymm10 = dx               */
	vmovapd	%xmm5, %xmm14			/* xmm14 = smalldens        */
	vmovapd	%xmm6, %xmm15			/* xmm15 = smalle           */

	.align	16
.Lloop:
	/* ---- flux differences divided by dx ---------------------------- */
	vmovupd	48(%rcx), %ymm0			/* F+[1..4]                 */
	vsubpd	8(%rcx), %ymm0, %ymm0		/* F+ - F-   (mom, energy)  */
	vdivpd	%ymm10, %ymm0, %ymm0		/* d_w = (F+-F-)/dx         */
	vmovsd	40(%rcx), %xmm1			/* F+[0]  (mass)            */
	vsubsd	(%rcx), %xmm1, %xmm1		/* F+[0] - F-[0]            */
	vdivsd	%xmm10, %xmm1, %xmm1		/* d_mass                   */

	/* ---- conservative vectors from s0 and s ------------------------ */
	vbroadcastsd (%rsi), %ymm2		/* rho0                     */
	vmovupd	8(%rsi), %ymm3			/* (vx0,vy0,vz0,q0)         */
	vmulpd	%ymm2, %ymm3, %ymm3		/* M0 = rho0*(u0,q0)        */

	vbroadcastsd (%rdx), %ymm4		/* rhos                     */
	vmovupd	8(%rdx), %ymm5			/* (vxs,vys,vzs,qs)         */
	vmulpd	%ymm4, %ymm5, %ymm5		/* Ms = rhos*(us,qs)        */

	/* ---- U = a*U0 + b*Us - theta*d -------------------------------- */
	vmulpd	%ymm11, %ymm3, %ymm3		/* a*M0                     */
	vmulpd	%ymm12, %ymm5, %ymm5		/* b*Ms                     */
	vaddpd	%ymm5, %ymm3, %ymm3
	vmulpd	%ymm13, %ymm0, %ymm0		/* theta*d                  */
	vsubpd	%ymm0, %ymm3, %ymm3		/* (m~x,m~y,m~z,E~)         */

	vmulsd	%xmm11, %xmm2, %xmm6		/* a*rho0                   */
	vmulsd	%xmm12, %xmm4, %xmm7		/* b*rhos                   */
	vaddsd	%xmm7, %xmm6, %xmm6
	vmulsd	%xmm13, %xmm1, %xmm1		/* theta*d_mass             */
	vsubsd	%xmm1, %xmm6, %xmm6		/* rho~                     */

	/* ---- floors and primitive recovery ---------------------------- */
	vmaxsd	%xmm14, %xmm6, %xmm6		/* rho+ = max(rho~,smalldens) */
	vbroadcastsd %xmm6, %ymm7
	vdivpd	%ymm7, %ymm3, %ymm3		/* (ux,uy,uz,E~/rho+)       */

	vmovsd	%xmm6, (%rdx)			/* store rho+               */
	vmovupd	%ymm3, 8(%rdx)			/* store u+ and E~/rho+     */

	vextractf128 $1, %ymm3, %xmm8		/* (uz, E~/rho+)            */
	vunpckhpd %xmm8, %xmm8, %xmm9		/* E~/rho+                  */
	vmaxsd	%xmm15, %xmm9, %xmm9		/* q+ = max(smalle, .)      */
	vmovsd	%xmm9, 32(%rdx)			/* store q+                 */

	vmulpd	%xmm3, %xmm3, %xmm0		/* (ux^2, uy^2)             */
	vhaddpd	%xmm0, %xmm0, %xmm0		/* ux^2+uy^2                */
	vmulsd	%xmm8, %xmm8, %xmm1		/* uz^2                     */
	vaddsd	%xmm1, %xmm0, %xmm0		/* |u+|^2                   */
	vmulsd	.Lhalf(%rip), %xmm0, %xmm0	/* k+ = 0.5*|u+|^2          */
	vsubsd	%xmm0, %xmm9, %xmm0		/* q+ - k+                  */
	vmaxsd	%xmm15, %xmm0, %xmm0		/* e+ = max(smalle, .)      */
	vmovsd	%xmm0, 40(%rdx)			/* store e+                 */

	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jne	.Lloop

	vzeroupper
.Ldone:
	ret
	.size	spark_rkupdate,.-spark_rkupdate

	.section .rodata
	.align	8
.Lhalf:
	.double	0.5

	.section .note.GNU-stack,"",@progbits
