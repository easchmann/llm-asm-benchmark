	.text
	.p2align 4
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
spark_rkupdate:
	# System V args: rdi=n, rsi=s0, rdx=s, rcx=flux
	# xmm0=dt, xmm1=dx, xmm2=c1, xmm3=c2, xmm4=c3, xmm5=smalldens, xmm6=smalle

	# tdx = c3*dt/dx  (theta = c3*dt, fold the 1/dx factor in)
	vmulsd	%xmm0, %xmm4, %xmm4
	vdivsd	%xmm1, %xmm4, %xmm4

	# broadcast constants (low lanes double as scalar copies)
	vpbroadcastq %xmm2, %ymm14	# a  = c1
	vpbroadcastq %xmm3, %ymm15	# b  = c2
	vpbroadcastq %xmm4, %ymm13	# tdx

	# rdi = end pointer = s + 48*n
	imulq	$48, %rdi, %rdi
	addq	%rdx, %rdi

	.p2align 4
.Lloop:
	vmovupd	(%rsi), %ymm0		# (rho0, vx0, vy0, vz0)
	vmovupd	(%rdx), %ymm1		# (rhoS, vxS, vyS, vzS)
	vmovupd	(%rcx), %ymm8		# F^- : mass, xmom, ymom, zmom
	vmovupd	40(%rcx), %ymm9		# F^+ : mass, xmom, ymom, zmom

	# U^0 = (rho0, rho0*vx0, rho0*vy0, rho0*vz0)
	vpbroadcastq %xmm0, %ymm2
	vmulpd	%ymm2, %ymm0, %ymm3
	vblendpd $1, %ymm0, %ymm3, %ymm4

	# U^s = (rhoS, rhoS*vxS, rhoS*vyS, rhoS*vzS)
	vpbroadcastq %xmm1, %ymm2
	vmulpd	%ymm2, %ymm1, %ymm3
	vblendpd $1, %ymm1, %ymm3, %ymm5

	vsubpd	%ymm8, %ymm9, %ymm8	# F^+ - F^-

	# U4 = a*U^0 + b*U^s - tdx*(F^+ - F^-) = (rho~, mx~, my~, mz~)
	vmulpd	%ymm14, %ymm4, %ymm4
	vmulpd	%ymm15, %ymm5, %ymm5
	vaddpd	%ymm5, %ymm4, %ymm4
	vmulpd	%ymm13, %ymm8, %ymm8
	vsubpd	%ymm8, %ymm4, %ymm4

	vmaxsd	%xmm5, %xmm4, %xmm7	# rho+ = max(rho~, smalldens)
	vpbroadcastq %xmm7, %ymm2	# rho+ x4
	vdivpd	%ymm2, %ymm4, %ymm3	# U4 / rho+
	vblendpd $1, %ymm2, %ymm3, %ymm3 # (rho+, ux+, uy+, uz+)

	vmovsd	32(%rsi), %xmm10	# q0
	vmovsd	32(%rdx), %xmm11	# qS (read before overwrite)
	vmovupd	%ymm3, (%rdx)		# store rho+, ux+, uy+, uz+

	# E~ = a*rho0*q0 + b*rhoS*qS - tdx*(F^+_e - F^-_e)
	vmulsd	%xmm0, %xmm10, %xmm10	# rho0*q0
	vmulsd	%xmm1, %xmm11, %xmm11	# rhoS*qS
	vmulsd	%xmm14, %xmm10, %xmm10	# *a
	vmulsd	%xmm15, %xmm11, %xmm11	# *b
	vaddsd	%xmm11, %xmm10, %xmm10
	vmovsd	32(%rcx), %xmm8		# F^-_e
	vmovsd	72(%rcx), %xmm9		# F^+_e
	vsubsd	%xmm8, %xmm9, %xmm9
	vmulsd	%xmm13, %xmm9, %xmm9
	vsubsd	%xmm9, %xmm10, %xmm10	# E~

	vdivsd	%xmm7, %xmm10, %xmm10	# E~ / rho+
	vmaxsd	%xmm6, %xmm10, %xmm10	# q+ = max(smalle, E~/rho+)
	vmovsd	%xmm10, 32(%rdx)	# store q+

	# k+ = 0.5*(ux+^2 + uy+^2 + uz+^2)
	vmulpd	%ymm3, %ymm3, %ymm4	# squares
	vextractf128 $1, %ymm4, %xmm8	# (uy+^2, uz+^2)
	vunpckhpd %xmm4, %xmm4, %xmm9	# ux+^2
	vunpckhpd %xmm8, %xmm8, %xmm2	# uz+^2
	vaddsd	%xmm2, %xmm8, %xmm8	# uy+^2 + uz+^2
	vaddsd	%xmm9, %xmm8, %xmm8
	vmulsd	.LC0(%rip), %xmm8, %xmm8	# k+

	vsubsd	%xmm8, %xmm10, %xmm10	# q+ - k+
	vmaxsd	%xmm6, %xmm10, %xmm10	# e+ = max(smalle, q+ - k+)
	vmovsd	%xmm10, 40(%rdx)	# store e+

	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	cmpq	%rdx, %rdi
	ja	.Lloop

	vzeroupper
	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section .rodata.cst8,"aM",@progbits,8
	.align 8
.LC0:
	.double	0.5
