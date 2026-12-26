	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function

# void spark_rkupdate(long n, const double *s0, double *s,
#                     const double *flux, double dt, double dx,
#                     double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# System V ABI:
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#   xmm5 = smalldens, xmm6 = smalle
#
# State layout per cell (6 doubles): DENS VELX VELY VELZ ENER EINT
# Flux layout per face (5 doubles): mass xmom ymom zmom energy

spark_rkupdate:
	testq	%rdi, %rdi
	jle	.Ldone
	divsd	%xmm1, %xmm0		# xmm0 = r = dt / dx
	movapd	.Lnegmask(%rip), %xmm15	# sign-bit mask (for exact negation)
	xorl	%eax, %eax		# i = 0

.Lcell:
	movsd	(%rsi), %xmm7		# d0 = a[DENS]
	movsd	(%rdx), %xmm8		# db = b[DENS]

	# ---- u[0] = c1*u0[0] + c2*us[0] + c3 * -(r*(fr[0]-fl[0])) ----
	movapd	%xmm2, %xmm9
	mulsd	%xmm7, %xmm9		# c1 * d0
	movapd	%xmm3, %xmm1
	mulsd	%xmm8, %xmm1		# c2 * db
	addsd	%xmm1, %xmm9
	movsd	40(%rcx), %xmm1		# fr[0]
	subsd	(%rcx), %xmm1		# fr[0]-fl[0]
	mulsd	%xmm0, %xmm1		# r*(fr-fl)
	xorpd	%xmm15, %xmm1		# -(r*(fr-fl))
	mulsd	%xmm4, %xmm1		# c3 * -(r*(fr-fl))
	addsd	%xmm1, %xmm9		# u[0]

	# ---- u[1] ----
	movapd	%xmm7, %xmm11
	mulsd	8(%rsi), %xmm11		# u0[1] = d0*a[VELX]
	mulsd	%xmm2, %xmm11		# c1*u0[1]
	movapd	%xmm8, %xmm1
	mulsd	8(%rdx), %xmm1		# us[1] = db*b[VELX]
	mulsd	%xmm3, %xmm1		# c2*us[1]
	addsd	%xmm1, %xmm11
	movsd	48(%rcx), %xmm1		# fr[1]
	subsd	8(%rcx), %xmm1		# -fl[1]
	mulsd	%xmm0, %xmm1
	xorpd	%xmm15, %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm11		# u[1]

	# ---- u[2] ----
	movapd	%xmm7, %xmm12
	mulsd	16(%rsi), %xmm12	# u0[2] = d0*a[VELY]
	mulsd	%xmm2, %xmm12
	movapd	%xmm8, %xmm1
	mulsd	16(%rdx), %xmm1		# us[2] = db*b[VELY]
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm12
	movsd	56(%rcx), %xmm1		# fr[2]
	subsd	16(%rcx), %xmm1		# -fl[2]
	mulsd	%xmm0, %xmm1
	xorpd	%xmm15, %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm12		# u[2]

	# ---- u[3] ----
	movapd	%xmm7, %xmm13
	mulsd	24(%rsi), %xmm13	# u0[3] = d0*a[VELZ]
	mulsd	%xmm2, %xmm13
	movapd	%xmm8, %xmm1
	mulsd	24(%rdx), %xmm1		# us[3] = db*b[VELZ]
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm13
	movsd	64(%rcx), %xmm1		# fr[3]
	subsd	24(%rcx), %xmm1		# -fl[3]
	mulsd	%xmm0, %xmm1
	xorpd	%xmm15, %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm13		# u[3]

	# ---- u[4] ----
	movapd	%xmm7, %xmm14
	mulsd	32(%rsi), %xmm14	# u0[4] = d0*a[ENER]
	mulsd	%xmm2, %xmm14
	movapd	%xmm8, %xmm1
	mulsd	32(%rdx), %xmm1		# us[4] = db*b[ENER]
	mulsd	%xmm3, %xmm1
	addsd	%xmm1, %xmm14
	movsd	72(%rcx), %xmm1		# fr[4]
	subsd	32(%rcx), %xmm1		# -fl[4]
	mulsd	%xmm0, %xmm1
	xorpd	%xmm15, %xmm1
	mulsd	%xmm4, %xmm1
	addsd	%xmm1, %xmm14		# u[4]

	# ---- primitive recovery ----
	maxsd	%xmm5, %xmm9		# rho = u[0] > smalldens ? u[0] : smalldens
	divsd	%xmm9, %xmm11		# vx = u[1]/rho
	divsd	%xmm9, %xmm12		# vy = u[2]/rho
	divsd	%xmm9, %xmm13		# vz = u[3]/rho
	divsd	%xmm9, %xmm14		# e  = u[4]/rho
	maxsd	%xmm6, %xmm14		# e = max(e, smalle)

	# ei = e - 0.5*(vx*vx + vy*vy + vz*vz)
	movapd	%xmm11, %xmm1
	mulsd	%xmm11, %xmm1		# vx*vx
	movapd	%xmm12, %xmm10
	mulsd	%xmm12, %xmm10		# vy*vy
	addsd	%xmm10, %xmm1
	movapd	%xmm13, %xmm10
	mulsd	%xmm13, %xmm10		# vz*vz
	addsd	%xmm10, %xmm1
	mulsd	.Lhalf(%rip), %xmm1	# 0.5 * sum
	movapd	%xmm14, %xmm10
	subsd	%xmm1, %xmm10		# ei
	maxsd	%xmm6, %xmm10		# ei = max(ei, smalle)

	# ---- store updated state ----
	movsd	%xmm9,  (%rdx)		# b[DENS] = rho
	movsd	%xmm11, 8(%rdx)		# b[VELX] = vx
	movsd	%xmm12, 16(%rdx)	# b[VELY] = vy
	movsd	%xmm13, 24(%rdx)	# b[VELZ] = vz
	movsd	%xmm14, 32(%rdx)	# b[ENER] = e
	movsd	%xmm10, 40(%rdx)	# b[EINT] = ei

	addq	$48, %rsi		# next cell of s0
	addq	$48, %rdx		# next cell of s
	addq	$40, %rcx		# next left face
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lcell

.Ldone:
	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section	.rodata.cst16,"aM",@progbits,16
	.align	16
.Lnegmask:
	.quad	0x8000000000000000	# negate low double via xorpd
	.quad	0x0000000000000000

	.section	.rodata.cst8,"aM",@progbits,8
	.align	8
.Lhalf:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
