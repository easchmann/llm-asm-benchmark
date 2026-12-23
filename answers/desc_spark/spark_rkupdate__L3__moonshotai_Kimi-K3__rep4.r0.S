# spark_rkupdate — x86-64, System V, GNU as (AT&T syntax), SSE2/AVX/AVX2 only
#
# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# Args:  rdi = n, rsi = s0, rdx = s, rcx = flux
#        xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#        xmm5 = smalldens, xmm6 = smalle
#
# Per cell i:
#   conserved = c1*U(s0[i]) + c2*U(s[i]) - ((c3*dt)/dx) * (F[i+1] - F[i])
#   rho  = max(conserved[0], smalldens)
#   vxyz = conserved[1..3] / rho
#   E    = max(conserved[4] / rho, smalle)
#   e    = max(E - 0.5*|v|^2, smalle)

	.text
	.p2align	4
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function
spark_rkupdate:
	# k = (c3*dt)/dx, then broadcast constants
	vmulsd	%xmm0, %xmm4, %xmm7		# xmm7 = c3*dt
	vdivsd	%xmm1, %xmm7, %xmm7		# xmm7 = (c3*dt)/dx
	vbroadcastsd	%xmm2, %ymm9		# ymm9  = c1
	vbroadcastsd	%xmm3, %ymm10		# ymm10 = c2
	vbroadcastsd	%xmm7, %ymm11		# ymm11 = k
	vbroadcastsd	.Lone(%rip), %ymm12	# ymm12 = [1,1,1,1]
	vmovapd	%xmm5, %xmm13			# xmm13 = smalldens
	vmovapd	%xmm6, %xmm14			# xmm14 = smalle
	vmovsd	.Lhalf(%rip), %xmm15		# xmm15 = 0.5

	.p2align	4
.Lcell:
	# ---- load states, build conserved values U = [rho, rho*u, rho*v, rho*w]
	vmovupd	(%rsi), %ymm0			# s0: rho0,u0,v0,w0
	vmovupd	32(%rsi), %xmm1			# s0: E0,(ie0)
	vbroadcastsd	%xmm0, %ymm2		# rho0 broadcast
	vmovupd	(%rdx), %ymm3			# s : rho,u,v,w
	vmovupd	32(%rdx), %xmm4			# s : E,(ie)
	vbroadcastsd	%xmm3, %ymm5		# rho  broadcast

	vblendpd	$14, %ymm2, %ymm12, %ymm6	# [1,rho0,rho0,rho0]
	vmulpd	%ymm6, %ymm0, %ymm6		# U0 = conserved(s0), lanes 0..3
	vmulpd	%xmm2, %xmm1, %xmm1		# U0 energy: [E0*rho0, junk]

	vblendpd	$14, %ymm5, %ymm12, %ymm7	# [1,rho,rho,rho]
	vmulpd	%ymm7, %ymm3, %ymm7		# U  = conserved(s), lanes 0..3
	vmulpd	%xmm5, %xmm4, %xmm4		# U  energy: [E*rho, junk]

	# ---- combined = c1*U0 + c2*U - k*(F[i+1] - F[i]), lanes 0..3
	vmulpd	%ymm6, %ymm9, %ymm8		# c1*U0
	vmulpd	%ymm7, %ymm10, %ymm0		# c2*U
	vaddpd	%ymm0, %ymm8, %ymm8
	vmovupd	40(%rcx), %ymm0			# right face comps 0..3
	vsubpd	(%rcx), %ymm0, %ymm0		# minus left face comps 0..3
	vmulpd	%ymm0, %ymm11, %ymm0		# k*(fr-fl)
	vsubpd	%ymm0, %ymm8, %ymm8		# ymm8 = [mass, mx, my, mz]

	# ---- combined energy (lane 4)
	vmulpd	%xmm1, %xmm9, %xmm1		# c1 * U0 energy
	vmulpd	%xmm4, %xmm10, %xmm4		# c2 * U energy
	vaddpd	%xmm4, %xmm1, %xmm1
	vmovsd	72(%rcx), %xmm0			# right face comp 4
	vsubsd	32(%rcx), %xmm0, %xmm0		# minus left face comp 4
	vmulsd	%xmm0, %xmm11, %xmm0
	vsubsd	%xmm0, %xmm1, %xmm1		# xmm1.0 = combined energy

	# ---- new density (clamped) and velocities
	vmaxsd	%xmm13, %xmm8, %xmm2		# rho_new = max(mass, smalldens)
	vbroadcastsd	%xmm2, %ymm3
	vdivpd	%ymm3, %ymm8, %ymm0		# [junk, vx, vy, vz]
	vblendpd	$14, %ymm0, %ymm3, %ymm6	# [rho_new, vx, vy, vz]
	vmovupd	%ymm6, (%rdx)			# store density + velocities

	# ---- new total energy per mass (clamped)
	vdivsd	%xmm2, %xmm1, %xmm7
	vmaxsd	%xmm14, %xmm7, %xmm7		# E_new

	# ---- new internal energy per mass: E_new - 0.5*(vx^2+vy^2+vz^2), clamped
	vunpckhpd	%xmm0, %xmm0, %xmm5	# xmm5.0 = vx
	vextractf128	$1, %ymm0, %xmm4	# xmm4 = [vy, vz]
	vmulsd	%xmm5, %xmm5, %xmm0		# vx^2
	vmulsd	%xmm4, %xmm4, %xmm1		# vy^2
	vaddsd	%xmm1, %xmm0, %xmm0
	vunpckhpd	%xmm4, %xmm4, %xmm1	# xmm1.0 = vz
	vmulsd	%xmm1, %xmm1, %xmm1		# vz^2
	vaddsd	%xmm1, %xmm0, %xmm0
	vmulsd	%xmm15, %xmm0, %xmm0		# *0.5
	vsubsd	%xmm0, %xmm7, %xmm0
	vmaxsd	%xmm14, %xmm0, %xmm0		# e_new

	vunpcklpd	%xmm0, %xmm7, %xmm7	# [E_new, e_new]
	vmovupd	%xmm7, 32(%rdx)			# store energies

	# ---- next cell
	addq	$48, %rsi
	addq	$48, %rdx
	addq	$40, %rcx
	decq	%rdi
	jnz	.Lcell

	vzeroupper
	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section	.rodata
	.p2align	3
.Lone:
	.double	1.0
.Lhalf:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
