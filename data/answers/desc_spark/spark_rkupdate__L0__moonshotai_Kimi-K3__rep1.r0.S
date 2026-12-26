/* spark_rkupdate: x86-64, System V calling convention, AVX (scalar VEX ops).
 *
 * Arguments:
 *   rdi  = n          rsi  = s0         rdx  = s          rcx  = flux
 *   xmm0 = dt         xmm1 = dx         xmm2 = c1         xmm3 = c2
 *   xmm4 = c3         xmm5 = smalldens  xmm6 = smalle
 *
 * s0/s hold 6 doubles per cell (stride 48 bytes):  DENS,VELX,VELY,VELZ,ENER,EINT
 * flux holds 5 doubles per face (stride 40 bytes): mass,xmom,ymom,zmom,energy
 * The evaluation order and maxsd operand order reproduce the C semantics
 * (including its NaN behavior) exactly.
 */
	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
spark_rkupdate:
	vdivsd	%xmm1, %xmm0, %xmm7	/* xmm7  = r = dt / dx */
	movq	%rdi, %rax		/* rax   = cell counter */
	.p2align 4
.Lloop:
	/* ---- c1 * u0[v]  into xmm8..xmm12 (u0 = a0 * {1,vx,vy,vz,E}) ---- */
	vmovsd	(%rsi), %xmm8		/* a0 = s0[DENS] */
	vmulsd	8(%rsi), %xmm8, %xmm9	/* a0*vx */
	vmulsd	16(%rsi), %xmm8, %xmm10	/* a0*vy */
	vmulsd	24(%rsi), %xmm8, %xmm11	/* a0*vz */
	vmulsd	32(%rsi), %xmm8, %xmm12	/* a0*E  */
	vmulsd	%xmm2, %xmm8, %xmm8	/* c1*u0[0] */
	vmulsd	%xmm2, %xmm9, %xmm9	/* c1*u0[1] */
	vmulsd	%xmm2, %xmm10, %xmm10	/* c1*u0[2] */
	vmulsd	%xmm2, %xmm11, %xmm11	/* c1*u0[3] */
	vmulsd	%xmm2, %xmm12, %xmm12	/* c1*u0[4] */
	/* ---- add c2 * us[v]  (us = b0 * {1,vx,vy,vz,E}) ---- */
	vmovsd	(%rdx), %xmm13		/* b0 = s[DENS] */
	vmulsd	%xmm3, %xmm13, %xmm14	/* c2*us[0] = c2*b0 */
	vaddsd	%xmm14, %xmm8, %xmm8
	vmulsd	8(%rdx), %xmm13, %xmm14
	vmulsd	%xmm3, %xmm14, %xmm14
	vaddsd	%xmm14, %xmm9, %xmm9
	vmulsd	16(%rdx), %xmm13, %xmm14
	vmulsd	%xmm3, %xmm14, %xmm14
	vaddsd	%xmm14, %xmm10, %xmm10
	vmulsd	24(%rdx), %xmm13, %xmm14
	vmulsd	%xmm3, %xmm14, %xmm14
	vaddsd	%xmm14, %xmm11, %xmm11
	vmulsd	32(%rdx), %xmm13, %xmm14
	vmulsd	%xmm3, %xmm14, %xmm14
	vaddsd	%xmm14, %xmm12, %xmm12
	/* ---- u[v] += c3 * -(r * (fr[v] - fl[v])) ---- */
	vmovsd	40(%rcx), %xmm14	/* fr[0] */
	vsubsd	(%rcx), %xmm14, %xmm14	/* fr - fl */
	vmulsd	%xmm7, %xmm14, %xmm14	/* r * diff */
	vmulsd	%xmm4, %xmm14, %xmm14	/* c3 * r * diff */
	vsubsd	%xmm14, %xmm8, %xmm8	/* u[0] */
	vmovsd	48(%rcx), %xmm14	/* fr[1] */
	vsubsd	8(%rcx), %xmm14, %xmm14
	vmulsd	%xmm7, %xmm14, %xmm14
	vmulsd	%xmm4, %xmm14, %xmm14
	vsubsd	%xmm14, %xmm9, %xmm9	/* u[1] */
	vmovsd	56(%rcx), %xmm14	/* fr[2] */
	vsubsd	16(%rcx), %xmm14, %xmm14
	vmulsd	%xmm7, %xmm14, %xmm14
	vmulsd	%xmm4, %xmm14, %xmm14
	vsubsd	%xmm14, %xmm10, %xmm10	/* u[2] */
	vmovsd	64(%rcx), %xmm14	/* fr[3] */
	vsubsd	24(%rcx), %xmm14, %xmm14
	vmulsd	%xmm7, %xmm14, %xmm14
	vmulsd	%xmm4, %xmm14, %xmm14
	vsubsd	%xmm14, %xmm11, %xmm11	/* u[3] */
	vmovsd	72(%rcx), %xmm14	/* fr[4] */
	vsubsd	32(%rcx), %xmm14, %xmm14
	vmulsd	%xmm7, %xmm14, %xmm14
	vmulsd	%xmm4, %xmm14, %xmm14
	vsubsd	%xmm14, %xmm12, %xmm12	/* u[4] */
	/* ---- primitive variables ---- */
	vmaxsd	%xmm5, %xmm8, %xmm8	/* rho = u0>smalldens ? u0 : smalldens */
	vdivsd	%xmm8, %xmm9, %xmm13	/* vx = u[1]/rho */
	vdivsd	%xmm8, %xmm10, %xmm14	/* vy = u[2]/rho */
	vdivsd	%xmm8, %xmm11, %xmm15	/* vz = u[3]/rho */
	vdivsd	%xmm8, %xmm12, %xmm0	/* e  = u[4]/rho */
	vmaxsd	%xmm0, %xmm6, %xmm0	/* e = smalle>e ? smalle : e */
	/* ---- ei = e - 0.5*(vx^2 + vy^2 + vz^2) ---- */
	vmulsd	%xmm13, %xmm13, %xmm1	/* vx^2 */
	vmulsd	%xmm14, %xmm14, %xmm9	/* vy^2 */
	vaddsd	%xmm9, %xmm1, %xmm1
	vmulsd	%xmm15, %xmm15, %xmm9	/* vz^2 */
	vaddsd	%xmm9, %xmm1, %xmm1
	vmulsd	.Lhalf(%rip), %xmm1, %xmm1
	vsubsd	%xmm1, %xmm0, %xmm9	/* ei */
	vmaxsd	%xmm9, %xmm6, %xmm9	/* eint = smalle>ei ? smalle : ei */
	/* ---- store updated state (in place) ---- */
	vmovsd	%xmm8, 0(%rdx)		/* DENS */
	vmovsd	%xmm13, 8(%rdx)		/* VELX */
	vmovsd	%xmm14, 16(%rdx)	/* VELY */
	vmovsd	%xmm15, 24(%rdx)	/* VELZ */
	vmovsd	%xmm0, 32(%rdx)		/* ENER */
	vmovsd	%xmm9, 40(%rdx)		/* EINT */
	/* ---- advance pointers ---- */
	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	subq	$1, %rax
	jne	.Lloop
	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section .rodata
	.p2align 3
.Lhalf:
	.double	0.5

	.section .note.GNU-stack,"",@progbits
