	.text
	.globl spark_rkupdate
	.type spark_rkupdate, @function
	.align 16

# void spark_rkupdate(long n, const double *s0, double *s,
#                     const double *flux, double dt, double dx,
#                     double c1, double c2, double c3,
#                     double smalldens, double smalle)

spark_rkupdate:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	subq	$32, %rsp

	# Save args
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# s0
	movq	%rdx, %r14		# s
	movq	%rcx, %r15		# flux

	# dt in xmm0, dx in xmm1, c1 in xmm2, c2 in xmm3, c3 in xmm4
	# smalldens in xmm5, smalle in xmm6
	# factor = c3 * dt / dx
	movsd	%xmm0, %xmm7
	divsd	%xmm1, %xmm7
	mulsd	%xmm4, %xmm7
	movsd	%xmm7, 0(%rsp)

	movsd	%xmm2, 8(%rsp)		# c1
	movsd	%xmm3, 16(%rsp)		# c2
	movsd	%xmm5, 24(%rsp)		# smalldens
	movsd	%xmm6, 32(%rsp)		# smalle

	movq	$0, %rax

.Lloop:
	cmpq	%r12, %rax
	jge	.Lend

	movq	%rax, %rbx		# i

	# s0 base = r13 + i*48
	leaq	(%r13, %rbx, 8), %r8
	addq	%rbx, %r8
	addq	%rbx, %r8
	addq	%rbx, %r8
	addq	%rbx, %r8
	addq	%rbx, %r8
	addq	%rbx, %r8
	addq	%rbx, %r8
	addq	%rbx, %r8
	addq	%rbx, %r8
	addq	%rbx, %r8
	addq	%rbx, %r8
	addq	%rbx, %r8
	addq	%rbx, %r8

	# s base = r14 + i*48
	leaq	(%r14, %rbx, 8), %r9
	addq	%rbx, %r9
	addq	%rbx, %r9
	addq	%rbx, %r9
	addq	%rbx, %r9
	addq	%rbx, %r9
	addq	%rbx, %r9
	addq	%rbx, %r9
	addq	%rbx, %r9
	addq	%rbx, %r9
	addq	%rbx, %r9
	addq	%rbx, %r9
	addq	%rbx, %r9
	addq	%rbx, %r9

	# --- mass (component 0) ---
	# rho_new = c1*rho0 + c2*rho_s - factor*(F[i+1][0] - F[i][0])
	movsd	(%r8), %xmm0		# rho0
	movsd	(%r9), %xmm1		# rho_s
	movsd	8(%rsp), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	16(%rsp), %xmm3
	mulsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2

	# flux: face i is at flux + i*40, face i+1 at flux + (i+1)*40
	# F[i][0] is at offset i*40 + 0
	# F[i+1][0] is at offset i*40 + 40
	movq	%rbx, %r10
	imulq	$40, %r10
	leaq	(%r15, %r10), %r10

	movsd	(%r10), %xmm4		# F[i][0]
	movsd	40(%r10), %xmm5	# F[i+1][0]
	subsd	%xmm4, %xmm5
	movsd	0(%rsp), %xmm4
	mulsd	%xmm5, %xmm4
	subsd	%xmm4, %xmm2

	# clamp density
	movsd	24(%rsp), %xmm3
	maxsd	%xmm3, %xmm2		# new_dens in xmm2
	movsd	%xmm2, (%r9)

	# --- vx (component 1) ---
	# vx_new = (c1*rho0*vx0 + c2*rho_s*vx_s - factor*(F[i+1][1] - F[i][1])) / new_dens
	movsd	8(%r8), %xmm0		# vx0
	movsd	8(%r9), %xmm1		# vx_s
	movsd	(%r8), %xmm3
	mulsd	%xmm0, %xmm3		# rho0*vx0
	movsd	8(%rsp), %xmm4
	mulsd	%xmm3, %xmm4		# c1 * rho0*vx0
	movsd	(%r9), %xmm0
	mulsd	%xmm1, %xmm0		# rho_s*vx_s
	movsd	16(%rsp), %xmm1
	mulsd	%xmm0, %xmm1		# c2 * rho_s*vx_s
	addsd	%xmm4, %xmm1

	movq	%rbx, %r10
	imulq	$40, %r10
	leaq	(%r15, %r10), %r10

	movsd	8(%r10), %xmm3		# F[i][1]
	movsd	48(%r10), %xmm4	# F[i+1][1]
	subsd	%xmm3, %xmm4
	movsd	0(%rsp), %xmm3
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1

	divsd	%xmm2, %xmm1
	movsd	%xmm1, 8(%r9)

	# --- vy (component 2) ---
	# vy_new = (c1*rho0*vy0 + c2*rho_s*vy_s - factor*(F[i+1][2] - F[i][2])) / new_dens
	movsd	16(%r8), %xmm0		# vy0
	movsd	16(%r9), %xmm1		# vy_s
	movsd	(%r8), %xmm3
	mulsd	%xmm0, %xmm3		# rho0*vy0
	movsd	8(%rsp), %xmm4
	mulsd	%xmm3, %xmm4		# c1 * rho0*vy0
	movsd	(%r9), %xmm0
	mulsd	%xmm1, %xmm0		# rho_s*vy_s
	movsd	16(%rsp), %xmm1
	mulsd	%xmm0, %xmm1		# c2 * rho_s*vy_s
	addsd	%xmm4, %xmm1

	movq	%rbx, %r10
	imulq	$40, %r10
	leaq	(%r15, %r10), %r10

	movsd	16(%r10), %xmm3		# F[i][2]
	movsd	56(%r10), %xmm4	# F[i+1][2]
	subsd	%xmm3, %xmm4
	movsd	0(%rsp), %xmm3
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1

	divsd	%xmm2, %xmm1
	movsd	%xmm1, 16(%r9)

	# --- vz (component 3) ---
	# vz_new = (c1*rho0*vz0 + c2*rho_s*vz_s - factor*(F[i+1][3] - F[i][3])) / new_dens
	movsd	24(%r8), %xmm0		# vz0
	movsd	24(%r9), %xmm1		# vz_s
	movsd	(%r8), %xmm3
	mulsd	%xmm0, %xmm3		# rho0*vz0
	movsd	8(%rsp), %xmm4
	mulsd	%xmm3, %xmm4		# c1 * rho0*vz0
	movsd	(%r9), %xmm0
	mulsd	%xmm1, %xmm0		# rho_s*vz_s
	movsd	16(%rsp), %xmm1
	mulsd	%xmm0, %xmm1		# c2 * rho_s*vz_s
	addsd	%xmm4, %xmm1

	movq	%rbx, %r10
	imulq	$40, %r10
	leaq	(%r15, %r10), %r10

	movsd	24(%r10), %xmm3		# F[i][3]
	movsd	64(%r10), %xmm4	# F[i+1][3]
	subsd	%xmm3, %xmm4
	movsd	0(%rsp), %xmm3
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1

	divsd	%xmm2, %xmm1
	movsd	%xmm1, 24(%r9)

	# --- etot (component 4) ---
	# etot_new = (c1*rho0*etot0 + c2*rho_s*etot_s - factor*(F[i+1][4] - F[i][4])) / new_dens
	movsd	32(%r8), %xmm0		# etot0
	movsd	32(%r9), %xmm1		# etot_s
	movsd	(%r8), %xmm3
	mulsd	%xmm0, %xmm3		# rho0*etot0
	movsd	8(%rsp), %xmm4
	mulsd	%xmm3, %xmm4		# c1 * rho0*etot0
	movsd	(%r9), %xmm0
	mulsd	%xmm1, %xmm0		# rho_s*etot_s
	movsd	16(%rsp), %xmm1
	mulsd	%xmm0, %xmm1		# c2 * rho_s*etot_s
	addsd	%xmm4, %xmm1

	movq	%rbx, %r10
	imulq	$40, %r10
	leaq	(%r15, %r10), %r10

	movsd	32(%r10), %xmm3		# F[i][4]
	movsd	72(%r10), %xmm4	# F[i+1][4]
	subsd	%xmm3, %xmm4
	movsd	0(%rsp), %xmm3
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1

	divsd	%xmm2, %xmm1

	# clamp etot
	movsd	32(%rsp), %xmm3
	maxsd	%xmm3, %xmm1
	movsd	%xmm1, 32(%r9)

	# --- ie (component 5) ---
	# ie = etot - 0.5*(vx^2 + vy^2 + vz^2), clamped to smalle
	movsd	8(%r9), %xmm0
	movsd	16(%r9), %xmm3
	movsd	24(%r9), %xmm4
	mulsd	%xmm0, %xmm0
	mulsd	%xmm3, %xmm3
	mulsd	%xmm4, %xmm4
	addsd	%xmm3, %xmm0
	addsd	%xmm4, %xmm0

	movsd	Lhalf(%rip), %xmm3
	mulsd	%xmm0, %xmm3		# ke = 0.5*speed2

	subsd	%xmm3, %xmm1		# ie = etot - ke

	movsd	32(%rsp), %xmm3
	maxsd	%xmm3, %xmm1
	movsd	%xmm1, 40(%r9)

	addq	$1, %rax
	jmp	.Lloop

.Lend:
	addq	$32, %rsp
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_rkupdate, .-spark_rkupdate

	.section .rodata
	.align 8
	.globl Lhalf
Lhalf:
	.double	0.5
