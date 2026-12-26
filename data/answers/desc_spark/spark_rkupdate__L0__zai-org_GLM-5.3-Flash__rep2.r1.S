	.section .rodata
	.align 16
.LChalf:
	.double	0.5
.LCone:
	.double	1.0

	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
	.p2align 4
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# SysV args: n=%rdi  s0=%rsi  s=%rdx  flux=%rcx
#            dt=%xmm0  dx=%xmm1  c1=%xmm2  c2=%xmm3  c3=%xmm4
#            smalldens=%xmm5  smalle=%xmm6
#
# register plan (loop-invariant):
#   ymm0 = c1 x4  (xmm0.lo = c1 scalar)      ymm7 = c3 x4  (xmm7.lo = c3)
#   ymm1 = c2 x4  (xmm1.lo = c2 scalar)      ymm3 = 1.0 x4
#   ymm2 = r  x4  (xmm2.lo = r  scalar)      ymm4 = 0.0 x4
#   smalldens scalar stays in xmm5, smalle stays in xmm6 (never overwritten)
spark_rkupdate:
	vdivsd	%xmm1, %xmm0, %xmm8		# r = dt / dx
	vbroadcastsd %xmm2, %ymm0		# c1 x4 (low lane = c1)
	vbroadcastsd %xmm3, %ymm1		# c2 x4 (low lane = c2)
	vbroadcastsd %xmm4, %ymm7		# c3 x4 (low lane = c3)
	vbroadcastsd %xmm8, %ymm2		# r  x4 (low lane = r)
	vmovddup .LCone(%rip), %ymm3		# 1.0 x4
	vxorpd	%ymm4, %ymm4, %ymm4		# 0.0 x4
	movq	%rcx, %r10			# flux pointer

	.p2align 4
.Lloop:
	# ---- fluxes: faces i (left) and i+1 (right) ----
	vmovupd	(%r10), %ymm8			# fl[0..3]
	vmovupd	40(%r10), %ymm9			# fr[0..3]
	vmovsd	32(%r10), %xmm10		# fl[4]
	vmovsd	72(%r10), %xmm11		# fr[4]

	vsubpd	%ymm8, %ymm9, %ymm9		# fr - fl
	vmulpd	%ymm2, %ymm9, %ymm9		# r*(fr-fl)
	vsubpd	%ymm9, %ymm4, %ymm9		# -(r*(fr-fl))
	vmulpd	%ymm7, %ymm9, %ymm9		# c3 * -(r*(fr-fl))

	vsubsd	%xmm10, %xmm11, %xmm11		# fr4 - fl4
	vmulsd	%xmm2, %xmm11, %xmm11		# r*(fr4-fl4)
	vsubsd	%xmm11, %xmm4, %xmm11		# negate
	vmulsd	%xmm7, %xmm11, %xmm11		# flux term for u[4]

	# ---- load u0 (from s0) and us (from old s) ----
	vmovupd	(%rsi), %ymm10			# a[0..3]
	vmovsd	32(%rsi), %xmm13		# a[4] = a[ENER]
	vmovupd	(%rdx), %ymm12			# b[0..3]
	vmovsd	32(%rdx), %xmm15		# b[4] = b[ENER]

	vmulsd	%xmm13, %xmm10, %xmm13		# u0[4] = a[DENS]*a[ENER]
	vmulsd	%xmm15, %xmm12, %xmm15		# us[4] = b[DENS]*b[ENER]

	# ---- u[4] ----
	vmulsd	%xmm0, %xmm13, %xmm13		# c1 * u0[4]
	vmulsd	%xmm1, %xmm15, %xmm15		# c2 * us[4]
	vaddsd	%xmm15, %xmm13, %xmm13
	vaddsd	%xmm11, %xmm13, %xmm13		# u[4]

	# ---- u0[0..3] = a[0] * [1, a1, a2, a3] ----
	vbroadcastsd %xmm10, %ymm15		# a[0] x4
	vblendpd $0x01, %ymm3, %ymm10, %ymm10	# [1, a1, a2, a3]
	vmulpd	%ymm15, %ymm10, %ymm10		# u0[0..3]

	# ---- us[0..3] = b[0] * [1, b1, b2, b3] ----
	vbroadcastsd %xmm12, %ymm15		# b[0] x4
	vblendpd $0x01, %ymm3, %ymm12, %ymm12	# [1, b1, b2, b3]
	vmulpd	%ymm15, %ymm12, %ymm12		# us[0..3]

	vmulpd	%ymm0, %ymm10, %ymm10		# c1 * u0
	vmulpd	%ymm1, %ymm12, %ymm12		# c2 * us
	vaddpd	%ymm12, %ymm10, %ymm10
	vaddpd	%ymm9, %ymm10, %ymm10		# u[0..3]

	# ---- densities, velocities, energies ----
	vmaxsd	%xmm5, %xmm10, %xmm8		# rho = max(u[0], smalldens)
	vbroadcastsd %xmm8, %ymm11		# rho x4
	vdivpd	%ymm11, %ymm10, %ymm10		# [u0/rho, vx, vy, vz]
	vdivsd	%xmm8, %xmm13, %xmm15		# e = u[4] / rho
	vmaxsd	%xmm6, %xmm15, %xmm15		# e = max(e, smalle)

	vblendpd $0x0E, %ymm10, %ymm11, %ymm11	# [rho, vx, vy, vz]
	vmovupd	%ymm11, (%rdx)			# store b[0..3]

	# ---- ei = e - 0.5*(vx^2 + vy^2 + vz^2) ----
	vblendpd $0x01, %ymm4, %ymm10, %ymm13	# [0, vx, vy, vz]
	vmulpd	%ymm13, %ymm13, %ymm13		# squares
	vextractf128 $0x01, %ymm13, %xmm12	# [vy^2, vz^2]
	vpermilpd $0x01, %xmm13, %xmm8		# low lane = vx^2
	vaddsd	%xmm8, %xmm12, %xmm12		# vx^2 + vy^2
	vunpckhpd %xmm12, %xmm12, %xmm8		# [vz^2, vz^2]
	vaddsd	%xmm8, %xmm12, %xmm12		# vx^2 + vy^2 + vz^2
	vmulsd	.LChalf(%rip), %xmm12, %xmm12	# * 0.5
	vsubsd	%xmm12, %xmm15, %xmm8		# ei = e - 0.5*sum
	vmaxsd	%xmm6, %xmm8, %xmm8		# ei = max(ei, smalle)

	vmovsd	%xmm8, 40(%rdx)			# b[EINT]
	vmovsd	%xmm15, 32(%rdx)		# b[ENER]

	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %r10
	decq	%rdi
	jne	.Lloop

	ret
.Lfnend:
	.size	spark_rkupdate, .Lfnend - spark_rkupdate
