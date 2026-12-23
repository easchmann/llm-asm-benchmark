	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
spark_rkupdate:
	/* rdi = n, rsi = s0, rdx = s, rcx = flux
	   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2,
	   xmm4 = c3, xmm5 = smalldens, xmm6 = smalle   */
	testq	%rdi, %rdi
	jle	.Lret

	vdivsd	%xmm1, %xmm0, %xmm7		/* dt/dx            */
	vmulsd	%xmm4, %xmm7, %xmm7		/* fac = c3*(dt/dx) */
	vbroadcastsd	%xmm7, %ymm7
	vbroadcastsd	%xmm2, %ymm2		/* c1     */
	vbroadcastsd	%xmm3, %ymm3		/* c2     */
	vbroadcastsd	%xmm6, %ymm6		/* smalle */
	vmovsd	.LChalf(%rip), %xmm8		/* 0.5    */

	.p2align 4
.Lloop:
	vbroadcastsd	(%rsi), %ymm9		/* d0 = s0[6i]  */
	vbroadcastsd	(%rdx), %ymm10		/* d1 = s [6i]  */

	/* ---- mass / density (scalar) ---- */
	vmulsd	%xmm2, %xmm9, %xmm11		/* c1*d0                */
	vmulsd	%xmm3, %xmm10, %xmm12		/* c2*d1                */
	vaddsd	%xmm12, %xmm11, %xmm11
	vmovsd	40(%rcx), %xmm12		/* mass flux, face i+1  */
	vsubsd	(%rcx), %xmm12, %xmm12		/*  - mass flux, face i */
	vmulsd	%xmm7, %xmm12, %xmm12
	vsubsd	%xmm12, %xmm11, %xmm11
	vmaxsd	%xmm5, %xmm11, %xmm11		/* dens = max(m,smalldens) */

	/* ---- momenta x,y,z + total energy (4-wide) ---- */
	vmulpd	8(%rsi), %ymm9, %ymm9		/* d0*[u0x,u0y,u0z,e0]  */
	vmulpd	8(%rdx), %ymm10, %ymm10		/* d1*[ux ,uy ,uz ,e ]  */
	vmulpd	%ymm2, %ymm9, %ymm9		/* *c1 */
	vmulpd	%ymm3, %ymm10, %ymm10		/* *c2 */
	vaddpd	%ymm10, %ymm9, %ymm9
	vmovupd	48(%rcx), %ymm12		/* flux[5(i+1)+1..4]    */
	vsubpd	8(%rcx), %ymm12, %ymm12		/*  - flux[5i+1..4]     */
	vmulpd	%ymm7, %ymm12, %ymm12
	vsubpd	%ymm12, %ymm9, %ymm9		/* [px,py,pz,E]         */
	vbroadcastsd	%xmm11, %ymm13
	vdivpd	%ymm13, %ymm9, %ymm9		/* [vx,vy,vz,etot]      */
	vmaxpd	%ymm6, %ymm9, %ymm10
	vblendpd	$8, %ymm10, %ymm9, %ymm9	/* clamp etot only */

	vmovsd	%xmm11, (%rdx)			/* density              */
	vmovupd	%ymm9, 8(%rdx)			/* vx,vy,vz,etot        */

	/* ---- internal energy = etot - 0.5*|v|^2, clamped ---- */
	vextractf128	$1, %ymm9, %xmm12	/* [vz, etot]           */
	vmulpd	%xmm9, %xmm9, %xmm13		/* [vx^2, vy^2]         */
	vmulsd	%xmm12, %xmm12, %xmm14		/* vz^2                 */
	vaddsd	%xmm14, %xmm13, %xmm15		/* vx^2+vz^2            */
	vunpckhpd	%xmm13, %xmm13, %xmm13	/* vy^2                 */
	vaddsd	%xmm13, %xmm15, %xmm15		/* |v|^2                */
	vmulsd	%xmm8, %xmm15, %xmm15		/* 0.5*|v|^2            */
	vunpckhpd	%xmm12, %xmm12, %xmm12	/* etot                 */
	vsubsd	%xmm15, %xmm12, %xmm12
	vmaxsd	%xmm6, %xmm12, %xmm12		/* eint                 */
	vmovsd	%xmm12, 40(%rdx)

	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jne	.Lloop

	vzeroupper
.Lret:
	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section .rodata.cst8,"aM",@progbits,8
	.align 8
.LChalf:
	.quad	0x3fe0000000000000		/* 0.5 */

	.section .note.GNU-stack,"",@progbits
