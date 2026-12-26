	.section .rodata
	.align	8
.LC_half:
	.double	0.5

	.text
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

	vdivsd	%xmm1, %xmm0, %xmm0		/* r = dt / dx                */
	vbroadcastsd %xmm0, %ymm13		/* ymm13 = r                   */
	vbroadcastsd %xmm2, %ymm10		/* ymm10 = c1                  */
	vbroadcastsd %xmm3, %ymm11		/* ymm11 = c2                  */
	vbroadcastsd %xmm4, %ymm12		/* ymm12 = c3                  */
	vmovapd	%xmm5, %xmm14			/* xmm14 = smalldens           */
	vmovapd	%xmm6, %xmm15			/* xmm15 = smalle              */
	vmovsd	.LC_half(%rip), %xmm9		/* xmm9  = 0.5                 */

	.align	16
.Lloop:
	/* ---- u0 = { a[0], a[0]*a[1..4] } --------------------------------- */
	vbroadcastsd (%rsi), %ymm0		/* a[DENS]                     */
	vmulpd	8(%rsi), %ymm0, %ymm1		/* u0[1..4]                    */

	/* ---- us = { b[0], b[0]*b[1..4] } --------------------------------- */
	vbroadcastsd (%rdx), %ymm2		/* b[DENS]                     */
	vmulpd	8(%rdx), %ymm2, %ymm3		/* us[1..4]                    */

	/* ---- flux term: c3 * (r * (fr - fl)) ----------------------------- */
	vmovupd	48(%rcx), %ymm4			/* fr[1..4]                    */
	vsubpd	8(%rcx), %ymm4, %ymm4		/* fr - fl                     */
	vmulpd	%ymm13, %ymm4, %ymm4		/* r * (fr - fl)               */
	vmulpd	%ymm12, %ymm4, %ymm4		/* c3 * ...                    */

	vmovsd	40(%rcx), %xmm5			/* fr[0]                       */
	vsubsd	(%rcx), %xmm5, %xmm5		/* fr[0] - fl[0]               */
	vmulsd	%xmm13, %xmm5, %xmm5
	vmulsd	%xmm12, %xmm5, %xmm5

	/* ---- u[v] = (c1*u0 + c2*us) - c3*(r*(fr-fl)) --------------------- */
	vmulpd	%ymm10, %ymm1, %ymm1
	vmulpd	%ymm11, %ymm3, %ymm3
	vaddpd	%ymm3, %ymm1, %ymm1
	vsubpd	%ymm4, %ymm1, %ymm1		/* ymm1 = u[1..4]              */

	vmulsd	%xmm10, %xmm0, %xmm0
	vmulsd	%xmm11, %xmm2, %xmm2
	vaddsd	%xmm2, %xmm0, %xmm0
	vsubsd	%xmm5, %xmm0, %xmm0		/* xmm0 = u[0]                 */

	/* ---- rho = u[0] > smalldens ? u[0] : smalldens ------------------- */
	vmaxsd	%xmm14, %xmm0, %xmm0
	vmovsd	%xmm0, (%rdx)			/* b[DENS] = rho               */

	/* ---- divide momenta / energy by rho ------------------------------ */
	vbroadcastsd %xmm0, %ymm6
	vdivpd	%ymm6, %ymm1, %ymm1		/* { vx, vy, vz, e }           */
	vmovupd	%ymm1, 8(%rdx)			/* b[VELX..ENER] (ENER fixed)  */

	vextractf128 $1, %ymm1, %xmm2		/* xmm2 = { vz, e }            */
	vunpckhpd %xmm2, %xmm2, %xmm8		/* xmm8 = e (raw)              */

	/* ---- e = smalle > e ? smalle : e --------------------------------- */
	vmaxsd	%xmm8, %xmm15, %xmm8
	vmovsd	%xmm8, 32(%rdx)			/* b[ENER] = e                 */

	/* ---- ei = e - 0.5*(vx*vx + vy*vy + vz*vz) ------------------------ */
	vmulpd	%xmm1, %xmm1, %xmm3		/* { vx*vx, vy*vy }            */
	vhaddpd	%xmm3, %xmm3, %xmm3		/* vx*vx + vy*vy               */
	vmulsd	%xmm2, %xmm2, %xmm4		/* vz*vz                       */
	vaddsd	%xmm4, %xmm3, %xmm3
	vmulsd	%xmm9, %xmm3, %xmm3		/* 0.5 * sum                   */
	vsubsd	%xmm3, %xmm8, %xmm3		/* ei                          */
	vmaxsd	%xmm3, %xmm15, %xmm3		/* smalle > ei ? smalle : ei   */
	vmovsd	%xmm3, 40(%rdx)			/* b[EINT]                     */

	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jne	.Lloop

.Ldone:
	vzeroupper
	ret
	.size	spark_rkupdate, .-spark_rkupdate
	.section .note.GNU-stack,"",@progbits
