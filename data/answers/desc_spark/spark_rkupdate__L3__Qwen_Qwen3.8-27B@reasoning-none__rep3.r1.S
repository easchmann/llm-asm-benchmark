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

	leaq	(%r13, %rbx, 8), %r8	# ptr_s0_base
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

	leaq	(%r14, %rbx, 8), %r9	# ptr_s_base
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

	# --- mass ---
	movsd	(%r8), %xmm0		# dens0
	movsd	(%r9), %xmm1		# dens_s
	movsd	8(%rsp), %xmm2
	mulsd	%xmm0, %xmm2
	movsd	16(%rsp), %xmm3
	mulsd	%xmm1, %xmm3
	addsd	%xmm3, %xmm2

	# flux: face i is at flux + i*5*8, face i+1 at flux + (i+1)*5*8
	# flux offset for face i, component 0: i*40
	# We need face i and face i+1
	# Let's compute flux base offset: i * 5 * 8 = i * 40
	movq	%rbx, %r10
	shlq	$3, %r10		# i*8
	shlq	$2, %r10		# i*32... wait, 5*8=40. Let's do i*40 differently.
	# Actually: i * 40. 40 = 32 + 8. Or just multiply.
	# Let's use: face0_offset = i * 40, face1_offset = (i+1)*40
	movq	%rbx, %r10
	imulq	$40, %r10		# i * 40
	leaq	(%r15, %r10), %r10	# ptr to face i, component 0

	movsd	(%r10), %xmm4		# flux[i][0] (mass)
	addq	$40, %r10
	movsd	(%r10), %xmm5		# flux[i+1][0]
	subsd	%xmm4, %xmm5
	movsd	0(%rsp), %xmm4
	mulsd	%xmm5, %xmm4
	subsd	%xmm4, %xmm2

	movsd	24(%rsp), %xmm3
	maxsd	%xmm3, %xmm2		# new_dens in xmm2
	movsd	%xmm2, (%r9)

	# --- vx ---
	movsd	8(%r8), %xmm0
	movsd	8(%r9), %xmm1
	movsd	(%r8), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	8(%rsp), %xmm4
	mulsd	%xmm3, %xmm4
	movsd	(%r9), %xmm0
	mulsd	%xmm1, %xmm0
	movsd	16(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	%xmm4, %xmm1

	movq	%rbx, %r10
	imulq	$40, %r10
	leaq	(%r15, %r10), %r10

	movsd	8(%r10), %xmm3
	addq	$40, %r10
	movsd	8(%r10), %xmm4
	subsd	%xmm3, %xmm4
	movsd	0(%rsp), %xmm3
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1

	divsd	%xmm2, %xmm1
	movsd	%xmm1, 8(%r9)

	# --- vy ---
	movsd	16(%r8), %xmm0
	movsd	16(%r9), %xmm1
	movsd	(%r8), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	8(%rsp), %xmm4
	mulsd	%xmm3, %xmm4
	movsd	(%r9), %xmm0
	mulsd	%xmm1, %xmm0
	movsd	16(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	%xmm4, %xmm1

	movq	%rbx, %r10
	imulq	$40, %r10
	leaq	(%r15, %r10), %r10

	movsd	16(%r10), %xmm3
	addq	$40, %r10
	movsd	16(%r10), %xmm4
	subsd	%xmm3, %xmm4
	movsd	0(%rsp), %xmm3
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1

	divsd	%xmm2, %xmm1
	movsd	%xmm1, 16(%r9)

	# --- vz ---
	movsd	24(%r8), %xmm0
	movsd	24(%r9), %xmm1
	movsd	(%r8), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	8(%rsp), %xmm4
	mulsd	%xmm3, %xmm4
	movsd	(%r9), %xmm0
	mulsd	%xmm1, %xmm0
	movsd	16(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	%xmm4, %xmm1

	movq	%rbx, %r10
	imulq	$40, %r10
	leaq	(%r15, %r10), %r10

	movsd	24(%r10), %xmm3
	addq	$40, %r10
	movsd	24(%r10), %xmm4
	subsd	%xmm3, %xmm4
	movsd	0(%rsp), %xmm3
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1

	divsd	%xmm2, %xmm1
	movsd	%xmm1, 24(%r9)

	# --- etot ---
	movsd	32(%r8), %xmm0
	movsd	32(%r9), %xmm1
	movsd	(%r8), %xmm3
	mulsd	%xmm0, %xmm3
	movsd	8(%rsp), %xmm4
	mulsd	%xmm3, %xmm4
	movsd	(%r9), %xmm0
	mulsd	%xmm1, %xmm0
	movsd	16(%rsp), %xmm1
	mulsd	%xmm0, %xmm1
	addsd	%xmm4, %xmm1

	movq	%rbx, %r10
	imulq	$40, %r10
	leaq	(%r15, %r10), %r10

	movsd	32(%r10), %xmm3
	addq	$40, %r10
	movsd	32(%r10), %xmm4
	subsd	%xmm3, %xmm4
	movsd	0(%rsp), %xmm3
	mulsd	%xmm4, %xmm3
	subsd	%xmm3, %xmm1

	divsd	%xmm2, %xmm1

	movsd	32(%rsp), %xmm3
	maxsd	%xmm3, %xmm1
	movsd	%xmm1, 32(%r9)

	# --- ie ---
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
