/*
 * spark_rkupdate -- one Runge-Kutta update of a cell state array.
 *
 *   void spark_rkupdate(long n, const double *s0, double *s,
 *                       const double *flux,
 *                       double dt, double dx,
 *                       double c1, double c2, double c3,
 *                       double smalldens, double smalle);
 *
 * System V AMD64 ABI:
 *   rdi : n            rsi : s0          rdx : s           rcx : flux
 *   xmm0: dt           xmm1: dx
 *   xmm2: c1           xmm3: c2          xmm4: c3
 *   xmm5: smalldens    xmm6: smalle
 *
 * Cell layout (6 doubles/cell): rho, vx, vy, vz, E, e
 * Face layout (5 doubles/face): mass, x-mom, y-mom, z-mom, energy
 *
 * All arithmetic follows the reference order of operations exactly:
 *   U0[k] = rho0 * (1, vx0, vy0, vz0, E0)
 *   Us[k] = rho  * (1, vx , vy , vz , E )
 *   W[k]  = c1*U0[k] + c2*Us[k] + c3 * (-(dt/dx) * (flux[i+1][k]-flux[i][k]))
 *   rho'  = max(W[0], smalldens)
 *   vx',vy',vz' = W[1]/rho', W[2]/rho', W[3]/rho'
 *   E'    = max(W[4]/rho', smalle)
 *   e'    = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle)
 *
 * Uses VEX-encoded scalar SSE2/AVX instructions only.
 */

	.file	"spark_rkupdate.S"

	.section	.rodata
	.align	8
.Lhalf:
	.double	0.5

	.text
	.p2align	4
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function

spark_rkupdate:
	.cfi_startproc

	testq	%rdi, %rdi			/* nothing to do for n <= 0 */
	jle	.Ldone

	/*
	 * Loop invariants:
	 *   xmm0 = dt/dx
	 *   xmm2 = c1, xmm3 = c2, xmm4 = c3
	 *   xmm5 = smalldens, xmm6 = smalle
	 * The argument registers are volatile, so we may keep them here.
	 */
	vdivsd	%xmm1, %xmm0, %xmm0		/* xmm0 = dt / dx */

	.p2align	4

.Lloop:
	/* ---------- s0[i]: rho0, vx0, vy0, vz0, E0 ---------- */
	vmovsd	0(%rsi), %xmm7			/* rho0 */
	vmovsd	8(%rsi), %xmm8			/* vx0  */
	vmovsd	16(%rsi), %xmm9			/* vy0  */
	vmovsd	24(%rsi), %xmm10		/* vz0  */
	vmovsd	32(%rsi), %xmm11		/* E0   */

	/* ---------- s[i]: rho, vx, vy, vz, E ---------- */
	/* (the internal energy s[i].e is not read) */
	vmovsd	0(%rdx), %xmm12			/* rho */
	vmovsd	8(%rdx), %xmm13			/* vx  */
	vmovsd	16(%rdx), %xmm14		/* vy  */
	vmovsd	24(%rdx), %xmm15		/* vz  */
	vmovsd	32(%rdx), %xmm1			/* E   */

	/* ==================== W[1] (x-momentum) ==================== */
	vmulsd	%xmm7, %xmm8, %xmm8		/* U0[1] = rho0*vx0        */
	vmulsd	%xmm2, %xmm8, %xmm8		/* c1*U0[1]                */
	vmulsd	%xmm12, %xmm13, %xmm13		/* Us[1] = rho*vx          */
	vmulsd	%xmm3, %xmm13, %xmm13		/* c2*Us[1]                */
	vaddsd	%xmm8, %xmm13, %xmm13		/* c1*U0[1] + c2*Us[1]     */
	vmovsd	48(%rcx), %xmm8			/* flux[i+1][1]            */
	vsubsd	8(%rcx), %xmm8, %xmm8		/*   - flux[i][1]          */
	vmulsd	%xmm0, %xmm8, %xmm8		/* (dt/dx)*diff            */
	vmulsd	%xmm4, %xmm8, %xmm8		/* c3*(dt/dx)*diff         */
	vsubsd	%xmm8, %xmm13, %xmm13		/* W[1]                    */

	/* ==================== W[2] (y-momentum) ==================== */
	vmulsd	%xmm7, %xmm9, %xmm9		/* U0[2] = rho0*vy0        */
	vmulsd	%xmm2, %xmm9, %xmm9		/* c1*U0[2]                */
	vmulsd	%xmm12, %xmm14, %xmm14		/* Us[2] = rho*vy          */
	vmulsd	%xmm3, %xmm14, %xmm14		/* c2*Us[2]                */
	vaddsd	%xmm9, %xmm14, %xmm14		/* c1*U0[2] + c2*Us[2]     */
	vmovsd	56(%rcx), %xmm9			/* flux[i+1][2]            */
	vsubsd	16(%rcx), %xmm9, %xmm9		/*   - flux[i][2]          */
	vmulsd	%xmm0, %xmm9, %xmm9		/* (dt/dx)*diff            */
	vmulsd	%xmm4, %xmm9, %xmm9		/* c3*(dt/dx)*diff         */
	vsubsd	%xmm9, %xmm14, %xmm14		/* W[2]                    */

	/* ==================== W[3] (z-momentum) ==================== */
	vmulsd	%xmm7, %xmm10, %xmm10		/* U0[3] = rho0*vz0        */
	vmulsd	%xmm2, %xmm10, %xmm10		/* c1*U0[3]                */
	vmulsd	%xmm12, %xmm15, %xmm15		/* Us[3] = rho*vz          */
	vmulsd	%xmm3, %xmm15, %xmm15		/* c2*Us[3]                */
	vaddsd	%xmm10, %xmm15, %xmm15		/* c1*U0[3] + c2*Us[3]     */
	vmovsd	64(%rcx), %xmm10		/* flux[i+1][3]            */
	vsubsd	24(%rcx), %xmm10, %xmm10	/*   - flux[i][3]          */
	vmulsd	%xmm0, %xmm10, %xmm10		/* (dt/dx)*diff            */
	vmulsd	%xmm4, %xmm10, %xmm10		/* c3*(dt/dx)*diff         */
	vsubsd	%xmm10, %xmm15, %xmm15		/* W[3]                    */

	/* ==================== W[4] (energy) ==================== */
	vmulsd	%xmm7, %xmm11, %xmm11		/* U0[4] = rho0*E0         */
	vmulsd	%xmm2, %xmm11, %xmm11		/* c1*U0[4]                */
	vmulsd	%xmm12, %xmm1, %xmm1		/* Us[4] = rho*E           */
	vmulsd	%xmm3, %xmm1, %xmm1		/* c2*Us[4]                */
	vaddsd	%xmm11, %xmm1, %xmm1		/* c1*U0[4] + c2*Us[4]     */
	vmovsd	72(%rcx), %xmm11		/* flux[i+1][4]            */
	vsubsd	32(%rcx), %xmm11, %xmm11	/*   - flux[i][4]          */
	vmulsd	%xmm0, %xmm11, %xmm11		/* (dt/dx)*diff            */
	vmulsd	%xmm4, %xmm11, %xmm11		/* c3*(dt/dx)*diff         */
	vsubsd	%xmm11, %xmm1, %xmm1		/* W[4]                    */

	/* ==================== W[0] (mass) ==================== */
	/* U0[0] = rho0, Us[0] = rho (conserved mass == volume density) */
	vmulsd	%xmm2, %xmm7, %xmm7		/* c1*rho0                 */
	vmulsd	%xmm3, %xmm12, %xmm12		/* c2*rho                  */
	vaddsd	%xmm12, %xmm7, %xmm7		/* c1*rho0 + c2*rho        */
	vmovsd	40(%rcx), %xmm8			/* flux[i+1][0]            */
	vsubsd	0(%rcx), %xmm8, %xmm8		/*   - flux[i][0]          */
	vmulsd	%xmm0, %xmm8, %xmm8		/* (dt/dx)*diff            */
	vmulsd	%xmm4, %xmm8, %xmm8		/* c3*(dt/dx)*diff         */
	vsubsd	%xmm8, %xmm7, %xmm7		/* W[0]                    */

	/* ---------------- density and velocities ---------------- */
	vmaxsd	%xmm5, %xmm7, %xmm7		/* rho' = max(W[0], smalldens) */
	vmovsd	%xmm7, 0(%rdx)			/* s[i].rho = rho'         */

	vdivsd	%xmm7, %xmm13, %xmm13		/* vx' = W[1]/rho'         */
	vdivsd	%xmm7, %xmm14, %xmm14		/* vy' = W[2]/rho'         */
	vdivsd	%xmm7, %xmm15, %xmm15		/* vz' = W[3]/rho'         */
	vmovsd	%xmm13, 8(%rdx)			/* s[i].vx = vx'           */
	vmovsd	%xmm14, 16(%rdx)		/* s[i].vy = vy'           */
	vmovsd	%xmm15, 24(%rdx)		/* s[i].vz = vz'           */

	/* ---------------- specific total energy ---------------- */
	vdivsd	%xmm7, %xmm1, %xmm1		/* W[4]/rho'               */
	vmaxsd	%xmm6, %xmm1, %xmm1		/* E' = max(W[4]/rho', smalle) */
	vmovsd	%xmm1, 32(%rdx)			/* s[i].E = E'             */

	/* ---------------- specific internal energy ---------------- */
	vmulsd	%xmm13, %xmm13, %xmm8		/* vx'^2                   */
	vmulsd	%xmm14, %xmm14, %xmm9		/* vy'^2                   */
	vmulsd	%xmm15, %xmm15, %xmm10		/* vz'^2                   */
	vaddsd	%xmm9, %xmm8, %xmm8		/* vx'^2 + vy'^2           */
	vaddsd	%xmm10, %xmm8, %xmm8		/*     + vz'^2             */
	vmulsd	.Lhalf(%rip), %xmm8, %xmm8	/* 0.5 * (...)             */
	vsubsd	%xmm8, %xmm1, %xmm1		/* E' - 0.5*(sum of sq)    */
	vmaxsd	%xmm6, %xmm1, %xmm1		/* e'   = max(..., smalle) */
	vmovsd	%xmm1, 40(%rdx)			/* s[i].e = e'             */

	/* ---------------- next cell ---------------- */
	addq	$48, %rsi			/* next s0 cell   */
	addq	$48, %rdx			/* next s cell    */
	addq	$40, %rcx			/* next face pair */
	decq	%rdi
	jne	.Lloop

.Ldone:
	.cfi_endproc
	.size	spark_rkupdate, .-spark_rkupdate

	.section	.note.GNU-stack,"",@progbits
