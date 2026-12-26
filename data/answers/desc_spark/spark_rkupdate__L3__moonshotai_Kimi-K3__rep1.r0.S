	.text
	.globl	spark_rkupdate
	.type	spark_rkupdate, @function

# void spark_rkupdate(long n, const double *s0, double *s, const double *flux,
#                     double dt, double dx, double c1, double c2, double c3,
#                     double smalldens, double smalle)
#
# SysV ABI:
#   rdi = n, rsi = s0, rdx = s, rcx = flux
#   xmm0 = dt, xmm1 = dx, xmm2 = c1, xmm3 = c2, xmm4 = c3,
#   xmm5 = smalldens, xmm6 = smalle

spark_rkupdate:
	divsd	%xmm1, %xmm0		# dt/dx
	mulsd	%xmm4, %xmm0		# * c3
	movapd	%xmm0, %xmm11		# xmm11 = factor = c3*dt/dx
	movapd	%xmm2, %xmm13		# xmm13 = c1
	movapd	%xmm3, %xmm12		# xmm12 = c2
	movapd	%xmm5, %xmm10		# xmm10 = smalldens
	movapd	%xmm6, %xmm9		# xmm9  = smalle
	movsd	.LC_half(%rip), %xmm8	# xmm8  = 0.5

	xorl	%eax, %eax		# i = 0
	testq	%rdi, %rdi
	jle	.Ldone

.Lloop:
	# ---- conserved variables from s0 (internal energy of s0 unused) ----
	movsd	0(%rsi), %xmm0		# mass0 = rho0
	movsd	8(%rsi), %xmm1
	mulsd	%xmm0, %xmm1		# mx0 = rho0*u0
	movsd	16(%rsi), %xmm2
	mulsd	%xmm0, %xmm2		# my0 = rho0*v0
	movsd	24(%rsi), %xmm3
	mulsd	%xmm0, %xmm3		# mz0 = rho0*w0
	movsd	32(%rsi), %xmm4
	mulsd	%xmm0, %xmm4		# E0  = rho0*e0  (conserved total energy)

	# ---- conserved variables from s (internal energy of s not read) ----
	movsd	0(%rdx), %xmm5		# mass_s = rho
	movsd	8(%rdx), %xmm6
	mulsd	%xmm5, %xmm6		# mx_s
	movsd	16(%rdx), %xmm7
	mulsd	%xmm5, %xmm7		# my_s
	movsd	24(%rdx), %xmm14
	mulsd	%xmm5, %xmm14		# mz_s
	movsd	32(%rdx), %xmm15
	mulsd	%xmm5, %xmm15		# E_s

	# ---- mass: c1*mass0 + c2*mass_s - factor*(FR0 - FL0) ----
	mulsd	%xmm13, %xmm0
	mulsd	%xmm12, %xmm5
	addsd	%xmm5, %xmm0
	movsd	40(%rcx), %xmm5		# right face, mass component
	subsd	0(%rcx), %xmm5		# minus left face
	mulsd	%xmm11, %xmm5
	subsd	%xmm5, %xmm0
	maxsd	%xmm10, %xmm0		# rho_new = max(mass, smalldens)
	movsd	%xmm0, 0(%rdx)
	# xmm0 = rho_new from here on

	# ---- x-momentum -> u_new ----
	mulsd	%xmm13, %xmm1
	mulsd	%xmm12, %xmm6
	addsd	%xmm6, %xmm1
	movsd	48(%rcx), %xmm6
	subsd	8(%rcx), %xmm6
	mulsd	%xmm11, %xmm6
	subsd	%xmm6, %xmm1
	divsd	%xmm0, %xmm1
	movsd	%xmm1, 8(%rdx)

	# ---- y-momentum -> v_new ----
	mulsd	%xmm13, %xmm2
	mulsd	%xmm12, %xmm7
	addsd	%xmm7, %xmm2
	movsd	56(%rcx), %xmm7
	subsd	16(%rcx), %xmm7
	mulsd	%xmm11, %xmm7
	subsd	%xmm7, %xmm2
	divsd	%xmm0, %xmm2
	movsd	%xmm2, 16(%rdx)

	# ---- z-momentum -> w_new ----
	mulsd	%xmm13, %xmm3
	mulsd	%xmm12, %xmm14
	addsd	%xmm14, %xmm3
	movsd	64(%rcx), %xmm14
	subsd	24(%rcx), %xmm14
	mulsd	%xmm11, %xmm14
	subsd	%xmm14, %xmm3
	divsd	%xmm0, %xmm3
	movsd	%xmm3, 24(%rdx)

	# ---- total energy per mass ----
	mulsd	%xmm13, %xmm4
	mulsd	%xmm12, %xmm15
	addsd	%xmm15, %xmm4
	movsd	72(%rcx), %xmm15
	subsd	32(%rcx), %xmm15
	mulsd	%xmm11, %xmm15
	subsd	%xmm15, %xmm4
	divsd	%xmm0, %xmm4
	maxsd	%xmm9, %xmm4		# E_new = max(E/rho_new, smalle)
	movsd	%xmm4, 32(%rdx)

	# ---- internal energy = max(E_new - 0.5*(u^2+v^2+w^2), smalle) ----
	movapd	%xmm1, %xmm5
	mulsd	%xmm1, %xmm5		# u^2
	movapd	%xmm2, %xmm6
	mulsd	%xmm2, %xmm6
	addsd	%xmm6, %xmm5		# u^2 + v^2
	movapd	%xmm3, %xmm6
	mulsd	%xmm3, %xmm6
	addsd	%xmm6, %xmm5		# u^2 + v^2 + w^2
	mulsd	%xmm8, %xmm5		# * 0.5
	subsd	%xmm5, %xmm4		# E_new - KE
	maxsd	%xmm9, %xmm4
	movsd	%xmm4, 40(%rdx)

	# ---- advance ----
	addq	$48, %rsi		# 6 doubles per cell
	addq	$48, %rdx
	addq	$40, %rcx		# 5 doubles per face
	incq	%rax
	cmpq	%rdi, %rax
	jl	.Lloop

.Ldone:
	ret
	.size	spark_rkupdate, .-spark_rkupdate

	.section .rodata.cst8,"aM",@progbits,8
	.align 8
.LC_half:
	.double	0.5

	.section	.note.GNU-stack,"",@progbits
