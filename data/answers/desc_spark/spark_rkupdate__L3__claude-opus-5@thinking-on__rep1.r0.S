/* call-id: 462657 */
/*
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * Integer args:  n -> %rdi, s0 -> %rsi, s -> %rdx, flux -> %rcx
 * SSE args:      dt -> %xmm0, dx -> %xmm1, c1 -> %xmm2, c2 -> %xmm3,
 *                c3 -> %xmm4, smalldens -> %xmm5, smalle -> %xmm6
 *
 * Layout: 6 doubles per cell in s0/s  (dens, vx, vy, vz, etot, eint)
 *         5 doubles per face in flux  (mass, mx, my, mz, energy)
 */

	.section .rodata
	.align 8
.Lhalf:
	.quad	0x3FE0000000000000		/* 0.5 */

	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
spark_rkupdate:
	testq	%rdi, %rdi
	jle	.Lret

	/* fac = c3 * (dt/dx) */
	vdivsd	%xmm1, %xmm0, %xmm7		/* dt/dx            */
	vmulsd	%xmm4, %xmm7, %xmm7		/* c3*(dt/dx)       */
	vbroadcastsd %xmm7, %ymm7		/* fac (all lanes)  */
	vbroadcastsd %xmm2, %ymm2		/* c1  (low = c1)   */
	vbroadcastsd %xmm3, %ymm3		/* c2  (low = c2)   */
	vbroadcastsd %xmm6, %ymm6		/* smalle (low kept)*/
	vmovsd	.Lhalf(%rip), %xmm15		/* 0.5              */

	.align 16
.Lloop:
	/* ---- densities of the two states ---- */
	vmovsd	(%rsi), %xmm8			/* d0 = s0[0] */
	vmovsd	(%rdx), %xmm9			/* d  = s[0]  */

	/* ---- component 0 : mass ---- */
	vmulsd	%xmm2, %xmm8, %xmm10		/* c1*d0 */
	vmulsd	%xmm3, %xmm9, %xmm11		/* c2*d  */
	vaddsd	%xmm11, %xmm10, %xmm10
	vmovsd	40(%rcx), %xmm11		/* flux[5*(i+1)+0] */
	vsubsd	(%rcx), %xmm11, %xmm11		/* right - left    */
	vmulsd	%xmm7, %xmm11, %xmm11		/* fac*(dF)        */
	vsubsd	%xmm11, %xmm10, %xmm10		/* mass value      */
	vmaxsd	%xmm5, %xmm10, %xmm10		/* newdens = max(.,smalldens) */

	/* ---- components 1..4 : mom_x, mom_y, mom_z, energy ---- */
	vbroadcastsd %xmm8, %ymm8		/* d0 broadcast */
	vbroadcastsd %xmm9, %ymm9		/* d  broadcast */

	vmovupd	8(%rsi), %ymm0			/* s0[1..4]            */
	vmulpd	%ymm8, %ymm0, %ymm0		/* d0 * s0[1..4]       */
	vmulpd	%ymm2, %ymm0, %ymm0		/* c1 * cons0          */

	vmovupd	8(%rdx), %ymm1			/* s[1..4]             */
	vmulpd	%ymm9, %ymm1, %ymm1		/* d * s[1..4]         */
	vmulpd	%ymm3, %ymm1, %ymm1		/* c2 * cons           */
	vaddpd	%ymm1, %ymm0, %ymm0

	vmovupd	48(%rcx), %ymm1			/* flux right [1..4]   */
	vsubpd	8(%rcx), %ymm1, %ymm1		/* right - left        */
	vmulpd	%ymm7, %ymm1, %ymm1		/* fac*(dF)            */
	vsubpd	%ymm1, %ymm0, %ymm0		/* momenta + energy    */

	/* divide all four by the new density */
	vbroadcastsd %xmm10, %ymm12
	vdivpd	%ymm12, %ymm0, %ymm0		/* vx, vy, vz, etot_raw */

	/* kinetic energy: 0.5*(vx^2+vy^2+vz^2) */
	vmulpd	%ymm0, %ymm0, %ymm1		/* squares */
	vextractf128 $1, %ymm1, %xmm13		/* (vz^2, etot^2) */
	vhaddpd	%xmm1, %xmm1, %xmm14		/* vx^2+vy^2 (both lanes) */
	vaddsd	%xmm13, %xmm14, %xmm14		/* + vz^2 */

	/* clamp only the total-energy lane with smalle */
	vmaxpd	%ymm6, %ymm0, %ymm1
	vblendpd $8, %ymm1, %ymm0, %ymm0	/* lane 3 <- clamped etot */

	/* internal energy */
	vextractf128 $1, %ymm0, %xmm13
	vunpckhpd %xmm13, %xmm13, %xmm13	/* etot in low lane */
	vmulsd	%xmm15, %xmm14, %xmm14		/* 0.5*v^2 */
	vsubsd	%xmm14, %xmm13, %xmm13		/* etot - 0.5*v^2 */
	vmaxsd	%xmm6, %xmm13, %xmm13		/* max(., smalle) */

	/* ---- store the six values ---- */
	vmovsd	%xmm10, (%rdx)			/* density        */
	vmovupd	%ymm0, 8(%rdx)			/* vx, vy, vz, etot */
	vmovsd	%xmm13, 40(%rdx)		/* internal energy */

	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jne	.Lloop

	vzeroupper
.Lret:
	ret
	.size	spark_rkupdate, .-spark_rkupdate
	.section .note.GNU-stack,"",@progbits
