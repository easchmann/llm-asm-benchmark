/* spark_rkupdate: Runge-Kutta style conservative update
 *
 * void spark_rkupdate(long n, const double *s0, double *s,
 *                     const double *flux, double dt, double dx,
 *                     double c1, double c2, double c3,
 *                     double smalldens, double smalle)
 *
 * Integer/pointer args:  rdi = n, rsi = s0, rdx = s, rcx = flux
 * FP args:  xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2,
 *           xmm4 = c3, xmm5 = smalldens, xmm6 = smalle
 *
 * State layout: 6 doubles per cell (dens, u, v, w, etot, eint)
 * Flux layout : 5 doubles per face (mass, momx, momy, momz, energy)
 *
 * Only SSE2/AVX (128-bit VEX) scalar instructions are used; no FMA,
 * no AVX-512, no calls.
 */

	.section .rodata
	.align	8
.LC_half:
	.quad	0x3fe0000000000000		/* 0.5 */

	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function

/* ---------------------------------------------------------------
 * CONSV k, out
 *
 * out = c1 * (dens0 * s0[k])  +  c2 * (dens * s[k])
 *          - fac * (flux[k + 5] - flux[k])
 *
 * where  xmm7 = dens0 (s0 density), xmm8 = dens (s density),
 *        xmm2 = c1, xmm3 = c2, xmm0 = fac = (dt/dx)*c3
 * Scratch: xmm10, xmm11
 * Valid for k = 1,2,3,4 (state index and flux index coincide).
 * --------------------------------------------------------------- */
	.macro	CONSV k, out
	vmovsd	(8*\k)(%rsi), %xmm10		/* s0[k]            */
	vmulsd	%xmm7, %xmm10, %xmm10		/* dens0 * s0[k]    */
	vmulsd	%xmm2, %xmm10, %xmm10		/* c1 * cons0       */
	vmovsd	(8*\k)(%rdx), %xmm11		/* s[k]             */
	vmulsd	%xmm8, %xmm11, %xmm11		/* dens * s[k]      */
	vmulsd	%xmm3, %xmm11, %xmm11		/* c2 * cons       */
	vaddsd	%xmm11, %xmm10, %xmm10		/* c1*cons0+c2*cons */
	vmovsd	(40+8*\k)(%rcx), %xmm11		/* right face flux  */
	vsubsd	(8*\k)(%rcx), %xmm11, %xmm11	/* fR - fL          */
	vmulsd	%xmm0, %xmm11, %xmm11		/* fac*(fR-fL)      */
	vsubsd	%xmm11, %xmm10, \out
	.endm

spark_rkupdate:
	.cfi_startproc
	testq	%rdi, %rdi
	jle	.Ldone

	/* fac = (dt / dx) * c3  -> xmm0 */
	vdivsd	%xmm1, %xmm0, %xmm0		/* dt/dx            */
	vmulsd	%xmm4, %xmm0, %xmm0		/* *(c3)            */

	/* xmm1 = 0.5 */
	vmovsd	.LC_half(%rip), %xmm1

	.align	16
.Lloop:
	/* ---- densities of the two states ---- */
	vmovsd	(%rsi), %xmm7			/* dens0            */
	vmovsd	(%rdx), %xmm8			/* dens             */

	/* ---- component 0: mass ---- */
	vmulsd	%xmm2, %xmm7, %xmm9		/* c1 * dens0       */
	vmulsd	%xmm3, %xmm8, %xmm10		/* c2 * dens        */
	vaddsd	%xmm10, %xmm9, %xmm9
	vmovsd	40(%rcx), %xmm10		/* right face mass  */
	vsubsd	(%rcx), %xmm10, %xmm10		/* fR - fL          */
	vmulsd	%xmm0, %xmm10, %xmm10
	vsubsd	%xmm10, %xmm9, %xmm9		/* new mass         */
	vmaxsd	%xmm5, %xmm9, %xmm9		/* dens = max(.,smalldens) */

	/* ---- components 1..3: momenta,  4: energy ---- */
	CONSV	1, %xmm12
	CONSV	2, %xmm13
	CONSV	3, %xmm14
	CONSV	4, %xmm15

	/* ---- primitive velocities ---- */
	vdivsd	%xmm9, %xmm12, %xmm12		/* u = momx/dens    */
	vdivsd	%xmm9, %xmm13, %xmm13		/* v = momy/dens    */
	vdivsd	%xmm9, %xmm14, %xmm14		/* w = momz/dens    */

	/* ---- total energy per mass ---- */
	vdivsd	%xmm9, %xmm15, %xmm15		/* etot = ener/dens */
	vmaxsd	%xmm6, %xmm15, %xmm15		/* max(.,smalle)    */

	/* ---- kinetic energy: 0.5*(u*u+v*v+w*w) ---- */
	vmulsd	%xmm12, %xmm12, %xmm10		/* u*u              */
	vmulsd	%xmm13, %xmm13, %xmm11		/* v*v              */
	vaddsd	%xmm11, %xmm10, %xmm10
	vmulsd	%xmm14, %xmm14, %xmm11		/* w*w              */
	vaddsd	%xmm11, %xmm10, %xmm10
	vmulsd	%xmm1, %xmm10, %xmm10		/* 0.5*|vel|^2      */

	/* ---- internal energy ---- */
	vsubsd	%xmm10, %xmm15, %xmm11		/* etot - ekin      */
	vmaxsd	%xmm6, %xmm11, %xmm11		/* max(.,smalle)    */

	/* ---- store the six primitive values ---- */
	vmovsd	%xmm9,  (%rdx)
	vmovsd	%xmm12, 8(%rdx)
	vmovsd	%xmm13, 16(%rdx)
	vmovsd	%xmm14, 24(%rdx)
	vmovsd	%xmm15, 32(%rdx)
	vmovsd	%xmm11, 40(%rdx)

	/* ---- advance ---- */
	addq	$48, %rsi			/* 6 doubles        */
	addq	$48, %rdx			/* 6 doubles        */
	addq	$40, %rcx			/* 5 doubles        */
	decq	%rdi
	jne	.Lloop

.Ldone:
	ret
	.cfi_endproc
	.size	spark_rkupdate, .-spark_rkupdate

	.section .note.GNU-stack,"",@progbits
