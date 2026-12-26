	.section .rodata
	.align 16
.Lsignmask:
	.quad	0x8000000000000000
	.quad	0x8000000000000000
.Lone:
	.double	1.0
.Lhalf:
	.double	0.5

	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function

/* void spark_rkupdate(long n,                 %rdi
                       const double *s0,      %rsi
                       double *s,             %rdx
                       const double *flux,    %rcx
                       double dt,             %xmm0
                       double dx,             %xmm1
                       double c1,             %xmm2
                       double c2,             %xmm3
                       double c3,             %xmm4
                       double smalldens,      %xmm5
                       double smalle)         %xmm6  */

spark_rkupdate:
	testq	%rdi, %rdi
	jle	.Ldone

	/* nt = -(dt/dx) */
	vdivsd	%xmm1, %xmm0, %xmm0
	vxorpd	.Lsignmask(%rip), %xmm0, %xmm0

	vbroadcastsd	%xmm0, %ymm11		/* nt         */
	vbroadcastsd	%xmm2, %ymm8		/* c1         */
	vbroadcastsd	%xmm3, %ymm9		/* c2         */
	vbroadcastsd	%xmm4, %ymm10		/* c3         */
	vmovapd		%xmm5, %xmm13		/* smalldens  */
	vmovapd		%xmm6, %xmm14		/* smalle     */
	vbroadcastsd	.Lone(%rip),  %ymm12	/* 1.0        */
	vmovsd		.Lhalf(%rip), %xmm15	/* 0.5        */

	.align 16
.Lloop:
	/* ---- U0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0, rho0*E0) ---- */
	vmovsd		(%rsi), %xmm0			/* rho0                  */
	vbroadcastsd	(%rsi), %ymm1			/* rho0 x4               */
	vblendpd	$1, %ymm12, %ymm1, %ymm1	/* (1, rho0, rho0, rho0) */
	vmovupd		(%rsi), %ymm2			/* (rho0,vx0,vy0,vz0)    */
	vmulpd		%ymm1, %ymm2, %ymm2		/* U0[0..3]              */
	vmovsd		32(%rsi), %xmm3			/* E0                    */
	vmulsd		%xmm0, %xmm3, %xmm3		/* U0[4] = rho0*E0       */

	/* ---- Us = (rho, rho*vx, rho*vy, rho*vz, rho*E) ---- */
	vbroadcastsd	(%rdx), %ymm4
	vblendpd	$1, %ymm12, %ymm4, %ymm5	/* (1, rho, rho, rho)    */
	vmovupd		(%rdx), %ymm6			/* (rho,vx,vy,vz)        */
	vmulpd		%ymm5, %ymm6, %ymm6		/* Us[0..3]              */
	vmovsd		32(%rdx), %xmm7			/* E                     */
	vmulsd		(%rdx), %xmm7, %xmm7		/* Us[4] = rho*E         */

	/* ---- flux difference: d[k] = flux[i+1][k] - flux[i][k] ---- */
	vmovupd		40(%rcx), %ymm1
	vsubpd		(%rcx), %ymm1, %ymm1		/* d[0..3]               */
	vmovsd		72(%rcx), %xmm5
	vsubsd		32(%rcx), %xmm5, %xmm5		/* d[4]                  */

	/* ---- W = c1*U0 + c2*Us + c3*(nt*d) ---- */
	vmulpd		%ymm11, %ymm1, %ymm1		/* nt*d                  */
	vmulpd		%ymm10, %ymm1, %ymm1		/* c3*(nt*d)             */
	vmulsd		%xmm11, %xmm5, %xmm5
	vmulsd		%xmm10, %xmm5, %xmm5

	vmulpd		%ymm8,  %ymm2, %ymm2		/* c1*U0                 */
	vmulsd		%xmm8,  %xmm3, %xmm3
	vmulpd		%ymm9,  %ymm6, %ymm6		/* c2*Us                 */
	vmulsd		%xmm9,  %xmm7, %xmm7

	vaddpd		%ymm6, %ymm2, %ymm2		/* c1*U0 + c2*Us         */
	vaddsd		%xmm7, %xmm3, %xmm3
	vaddpd		%ymm1, %ymm2, %ymm2		/* W[0..3]               */
	vaddsd		%xmm5, %xmm3, %xmm3		/* W[4]                  */

	/* ---- rho' = max(W[0], smalldens) ---- */
	vmaxsd		%xmm13, %xmm2, %xmm0
	vbroadcastsd	%xmm0, %ymm4			/* rho' x4               */

	/* ---- velocities, one packed divide (lane 0 is a dummy) ---- */
	vdivpd		%ymm4, %ymm2, %ymm2		/* (-, vx', vy', vz')    */
	vblendpd	$1, %ymm4, %ymm2, %ymm6		/* (rho', vx', vy', vz') */
	vmovupd		%ymm6, (%rdx)

	/* ---- E' = max(W[4]/rho', smalle) ---- */
	vdivsd		%xmm0, %xmm3, %xmm3
	vmaxsd		%xmm14, %xmm3, %xmm3
	vmovsd		%xmm3, 32(%rdx)

	/* ---- e' = max(E' - 0.5*((vx'^2 + vy'^2) + vz'^2), smalle) ---- */
	vpermilpd	$1, %xmm2, %xmm5		/* vx'                   */
	vextractf128	$1, %ymm2, %xmm6		/* (vy', vz')            */
	vmulsd		%xmm5, %xmm5, %xmm5		/* vx'^2                 */
	vmulsd		%xmm6, %xmm6, %xmm7		/* vy'^2                 */
	vaddsd		%xmm7, %xmm5, %xmm5		/* vx'^2 + vy'^2         */
	vpermilpd	$1, %xmm6, %xmm6		/* vz'                   */
	vmulsd		%xmm6, %xmm6, %xmm6		/* vz'^2                 */
	vaddsd		%xmm6, %xmm5, %xmm5		/* sum                   */
	vmulsd		%xmm15, %xmm5, %xmm5		/* 0.5*sum               */
	vsubsd		%xmm5, %xmm3, %xmm5		/* E' - ke               */
	vmaxsd		%xmm14, %xmm5, %xmm5
	vmovsd		%xmm5, 40(%rdx)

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
