	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# System V ABI:
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#   xmm5 = smalldens, xmm6 = smalle
#
# Update formula per cell i (k = 0..4):
#   W[k] = c1*U0[k] + c2*Us[k] + c3 * (-(dt/dx) * (flux[i+1][k] - flux[i][k]))
#        = c1*U0[k] + c2*Us[k] + K * (flux[i][k] - flux[i+1][k])
#   with K = c3*dt/dx (computed once, hoisted out of the loop).
#
# Components k = 1..4 are handled as one ymm vector:
#   s0/s cell elements 1..4 (vx, vy, vz, E) are contiguous,
#   flux face elements 1..4 (x-mom, y-mom, z-mom, energy) are contiguous.
# Component k = 0 (mass) is handled with scalar code.

spark_rkupdate:
	# K = c3 * (dt/dx)  (scalar, kept in xmm9)
	vdivsd	%xmm1, %xmm0, %xmm0		# dt/dx
	vmulsd	%xmm4, %xmm0, %xmm9		# K = c3*(dt/dx)

	# scalar copies of c1 and c2
	vmovapd	%xmm2, %xmm7			# c1
	vmovapd	%xmm3, %xmm8			# c2

	# broadcast constants for the 4-wide vector part
	vbroadcastsd	%xmm2, %ymm12		# c1
	vbroadcastsd	%xmm3, %ymm13		# c2
	vbroadcastsd	%xmm9, %ymm14		# K

	vmovsd	.LChalf(%rip), %xmm15		# 0.5

	xorl	%r8d, %r8d			# i = 0

	.p2align	4
.Lloop:
	# ---- component k = 0 (mass), scalar ----
	vmovsd	(%rsi), %xmm0			# rho0 = s0[6*i+0]
	vmulsd	%xmm7, %xmm0, %xmm0		# c1*rho0
	vmovsd	(%rdx), %xmm1			# rho  = s[6*i+0]
	vmulsd	%xmm8, %xmm1, %xmm1		# c2*rho
	vmovsd	(%rcx), %xmm2			# flux[i][0]
	vsubsd	40(%rcx), %xmm2, %xmm2		# flux[i][0] - flux[i+1][0]
	vmulsd	%xmm9, %xmm2, %xmm2		# K*(fL0 - fR0)
	vaddsd	%xmm1, %xmm0, %xmm0
	vaddsd	%xmm2, %xmm0, %xmm0		# W[0]
	vmaxsd	%xmm5, %xmm0, %xmm0		# rho' = max(W[0], smalldens)

	# ---- components k = 1..4, vector ----
	vbroadcastsd	(%rsi), %ymm1		# rho0 x4
	vmulpd	8(%rsi), %ymm1, %ymm1		# U0[1..4] = rho0*(vx0,vy0,vz0,E0)
	vmulpd	%ymm12, %ymm1, %ymm1		# c1*U0[1..4]

	vbroadcastsd	(%rdx), %ymm2		# rho x4
	vmulpd	8(%rdx), %ymm2, %ymm2		# Us[1..4] = rho*(vx,vy,vz,E)
	vmulpd	%ymm13, %ymm2, %ymm2		# c2*Us[1..4]

	vmovupd	8(%rcx), %ymm3			# flux[i][1..4]
	vsubpd	48(%rcx), %ymm3, %ymm3		# flux[i][1..4] - flux[i+1][1..4]
	vmulpd	%ymm14, %ymm3, %ymm3		# K*(fL - fR)

	vaddpd	%ymm2, %ymm1, %ymm1
	vaddpd	%ymm3, %ymm1, %ymm1		# W[1..4]

	vbroadcastsd	%xmm0, %ymm4		# rho' x4
	vdivpd	%ymm4, %ymm1, %ymm1		# (vx', vy', vz', W4/rho')

	# ---- store rho', vx', vy', vz' ----
	vmovsd	%xmm0, (%rdx)			# rho'
	vmovupd	%xmm1, 8(%rdx)			# vx', vy'
	vextractf128	$1, %ymm1, %xmm2	# (vz', W4/rho')
	vmovsd	%xmm2, 24(%rdx)			# vz'

	# ---- E' = max(W[4]/rho', smalle) ----
	vunpckhpd	%xmm2, %xmm2, %xmm3	# W4/rho'
	vmaxsd	%xmm6, %xmm3, %xmm3		# E'
	vmovsd	%xmm3, 32(%rdx)			# E'

	# ---- e' = max(E' - 0.5*(vx'^2 + vy'^2 + vz'^2), smalle) ----
	vmovapd	%xmm1, %xmm4			# (vx', vy')
	vunpckhpd	%xmm4, %xmm4, %xmm10	# vy'
	vmulsd	%xmm4, %xmm4, %xmm4		# vx'^2
	vmulsd	%xmm10, %xmm10, %xmm10		# vy'^2
	vmulsd	%xmm2, %xmm2, %xmm11		# vz'^2
	vaddsd	%xmm10, %xmm4, %xmm4
	vaddsd	%xmm11, %xmm4, %xmm4		# vx'^2 + vy'^2 + vz'^2
	vmulsd	%xmm15, %xmm4, %xmm4		# 0.5 * (...)
	vsubsd	%xmm4, %xmm3, %xmm10		# E' - 0.5*(...)
	vmaxsd	%xmm6, %xmm10, %xmm10		# e'
	vmovsd	%xmm10, 40(%rdx)		# e'

	# advance pointers (6 doubles/cell, 5 doubles/face) and loop
	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	incq	%r8
	cmpq	%r8, %rdi
	ja	.Lloop

	vzeroupper
	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section	.rodata.cst8,"aM",@progbits,8
	.align	8
.LChalf:
	.double	0.5
