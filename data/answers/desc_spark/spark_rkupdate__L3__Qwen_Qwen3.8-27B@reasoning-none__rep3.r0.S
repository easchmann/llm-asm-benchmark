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
	subq	$64, %rsp

	# Save args
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# s0
	movq	%rdx, %r14		# s
	movq	%rcx, %r15		# flux

	# factor3 = c3 * dt / dx
	divsd	%xmm1, %xmm0
	mulsd	%xmm4, %xmm0
	movsd	%xmm0, 0(%rsp)

	movsd	%xmm2, 8(%rsp)		# c1
	movsd	%xmm3, 16(%rsp)		# c2
	movsd	%xmm5, 24(%rsp)		# smalldens
	movsd	%xmm6, 32(%rsp)		# smalle

	movq	$0, %rax

.Lloop:
	cmpq	%r12, %rax
	jge	.Lend

	movq	%rax, %rbx		# i

	leaq	(%r13, %rbx, 48), %r12	# ptr_s0
	leaq	(%r14, %rbx, 48), %r13	# ptr_s

	# --- mass ---
	movsd	(%r12), %xmm0		# dens0
	movsd	(%r13), %xmm1		# dens_s
	movsd	8(%rsp), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	16(%rsp), %xmm3
	mulsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2

	movq	%rbx, %rcx
	shlq	$3, %rcx
	leaq	(%r15, %rcx, 5), %rcx
	movsd	(%rcx), %xmm4
	addq	$40, %rcx
	movsd	(%rcx), %xmm5
	subsd	%xmm4, %xmm5
	movsd	0(%rsp), %xmm4
	mulsd	%xmm5, %xmm4
	subsd	%xmm4, %xmm2

	movsd	24(%rsp), %xmm3
	maxsd	%xmm3, %xmm2		# new_dens in xmm2
	movsd	%xmm2, (%r13)

	# --- vx ---
	movsd	8(%r12), %xmm0
	movsd	8(%r13), %xmm1
	movsd	(%r12), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	8(%rsp), %xmm4
	mulsd	%xmm3, %xmm4
	movsd	(%r13), %xmm0
	mulsd	%xmm1, %xmm0
	movsd	16(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	%xmm4, %xmm1

	movq	%rbx, %rcx
	shlq	$3, %rcx
	leaq	(%r15, %rcx, 5), %rcx
	movsd	8(%rcx), %xmm3
	addq	$40, %rcx
	movsd	8(%rcx), %xmm4
	subsd	%xmm3, %xmm4
	movsd	0(%rsp), %xmm3
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1

	divsd	%xmm2, %xmm1
	movsd	%xmm1, 8(%r13)

	# --- vy ---
	movsd	16(%r12), %xmm0
	movsd	16(%r13), %xmm1
	movsd	(%r12), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	8(%rsp), %xmm4
	mulsd	%xmm3, %xmm4
	movsd	(%r13), %xmm0
	mulsd	%xmm1, %xmm0
	movsd	16(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	%xmm4, %xmm1

	movq	%rbx, %rcx
	shlq	$3, %rcx
	leaq	(%r15, %rcx, 5), %rcx
	movsd	16(%rcx), %xmm3
	addq	$40, %rcx
	movsd	16(%rcx), %xmm4
	subsd	%xmm3, %xmm4
	movsd	0(%rsp), %xmm3
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1

	divsd	%xmm2, %xmm1
	movsd	%xmm1, 16(%r13)

	# --- vz ---
	movsd	24(%r12), %xmm0
	movsd	24(%r13), %xmm1
	movsd	(%r12), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	8(%rsp), %xmm4
	mulsd	%xmm3, %xmm4
	movsd	(%r13), %xmm0
	mulsd	%xmm1, %xmm0
	movsd	16(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	%xmm4, %xmm1

	movq	%rbx, %rcx
	shlq	$3, %rcx
	leaq	(%r15, %rcx, 5), %rcx
	movsd	24(%rcx), %xmm3
	addq	$40, %rcx
	movsd	24(%rcx), %xmm4
	subsd	%xmm3, %xmm4
	movsd	0(%rsp), %xmm3
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1

	divsd	%xmm2, %xmm1
	movsd	%xmm1, 24(%r13)

	# --- etot ---
	movsd	32(%r12), %xmm0
	movsd	32(%r13), %xmm1
	movsd	(%r12), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	8(%rsp), %xmm4
	mulsd	%xmm3, %xmm4
	movsd	(%r13), %xmm0
	mulsd	%xmm1, %xmm0
	movsd	16(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	%xmm4, %xmm1

	movq	%rbx, %rcx
	shlq	$3, %rcx
	leaq	(%r15, %rcx, 5), %rcx
	movsd	32(%rcx), %xmm3
	addq	$40, %rcx
	movsd	32(%rcx), %xmm4
	subsd	%xmm3, %xmm4
	movsd	0(%rsp), %xmm3
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1

	divsd	%xmm2, %xmm1

	movsd	32(%rsp), %xmm3
	maxsd	%xmm3, %xmm1
	movsd	%xmm1, 32(%r13)

	# --- ie ---
	movsd	8(%r13), %xmm0
	movsd	16(%r13), %xmm3
	movsd	24(%r13), %xmm4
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
	movsd	%xmm1, 40(%r13)

	incl	%rax
	jmp	.Lloop

.Lend:
	addq	$64, %rsp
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
