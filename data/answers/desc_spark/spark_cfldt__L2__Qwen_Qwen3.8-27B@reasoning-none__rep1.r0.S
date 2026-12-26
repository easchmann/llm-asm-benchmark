	.text
	.globl spark_cfldt
	.type spark_cfldt, @function

spark_cfldt:
	# Arguments:
	# %rdi = n (long)
	# %rsi = q (const double *)
	# %xmm0 = dx (double)
	# %xmm1 = cfl (double)

	# Save callee-saved registers we'll use
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp

	# Load arguments
	movq	%rdi, %r14       # n
	movq	%rsi, %r13       # q pointer

	# dx and cfl are in %xmm0 and %xmm1
	movsd	%xmm0, -8(%rbp)  # save dx
	movsd	%xmm1, -16(%rbp)  # save cfl

	# If n == 0, return DBL_MAX (but n >= 1 per spec, still handle)
	cmpq	$0, %r14
	jne	.Lstart_loop

	# Load DBL_MAX: 0x7FEFFFFFFFFFFFFF
	movq	$0x7FEFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm0
	unpcklpd	%xmm0, %xmm0   # now both halves are the same
	jmp	.Ldone

.Lstart_loop:
	# R_star = 0.0
	pxor	%xmm2, %xmm2     # R_star in xmm2 (both halves 0)

	# lambda = 1/dx
	movsd	-8(%rbp), %xmm3   # dx
	pxor	%xmm0, %xmm0
	movsd	$1.0, %xmm0       # hmm, need to load 1.0
	# Let's load 1.0 properly
	# Use movsd from memory: 1.0 = 0x3FF0000000000000
	movq	$0x3FF0000000000000, %rax
	movq	%rax, %xmm0
	movsd	%xmm0, -24(%rbp)  # save 1.0
	movsd	-24(%rbp), %xmm0  # 1.0
	divsd	-8(%rbp), %xmm0   # 1.0 / dx = lambda

	# Loop over cells
	movq	%r14, %rcx       # i = 0
	movq	%r13, %r12       # base pointer q

.Lloop:
	cmpq	%r14, %rcx
	jae	.Lafter_loop

	# Cell i is at q + 8*7*i
	# 7*i = 7*i
	movq	%rcx, %rax
	movq	$7, %rdx
	mulq	%rdx              # rax = 7*i
	shlq	$3, %rax          # rax = 56*i (bytes)
	lea	(%r12, %rax), %r15 # r15 = &q[7*i]

	# Load density (index 0), x-velocity (index 1), pressure (index 4)
	# rho = q[7*i + 0]
	movsd	0(%r15), %xmm4   # rho
	# u = q[7*i + 1]
	movsd	8(%r15), %xmm5   # u (x-velocity)
	# p = q[7*i + 4]
	movsd	32(%r15), %xmm6  # pressure
	# gamma = q[7*i + 5]
	movsd	40(%r15), %xmm7  # gamma

	# a_i^2 = gamma * p / rho
	mulsd	%xmm6, %xmm7     # gamma * p
	divsd	%xmm4, %xmm7     # (gamma * p) / rho = a_i^2

	# sqrt(a_i^2)
	sqrtsd	%xmm7, %xmm7   # sqrt(a_i^2)

	# |u|: take absolute value of u
	movsd	%xmm5, %xmm8
	# u might be negative; compute |u|
	# We can use: if u < 0, |u| = -u, else |u| = u
	# Use comisd to check sign
	comisd	%xmm5, %xmm8   # compare u with u (always false)
	# Better: just check if u < 0
	pxor	%xmm0, %xmm0
	comisd	%xmm0, %xmm5   # compare u with 0.0
	jnl	.Lu_positive
	# u is negative, negate it
	xorpd	%xmm5, %xmm5   # negate u (flip sign bit)
.Lu_positive:
	# Now xmm5 = |u|
	# s_i = |u| + sqrt(a_i^2)
	addsd	%xmm7, %xmm5   # s_i = |u| + sqrt(a_i^2)

	# R_i = s_i * lambda
	mulsd	%xmm0, %xmm5   # R_i = s_i * lambda

	# cfl * R_i
	movsd	-16(%rbp), %xmm9  # cfl
	mulsd	%xmm5, %xmm9    # cfl * R_i

	# cfl * R_star
	movsd	-16(%rbp), %xmm10 # cfl
	mulsd	%xmm2, %xmm10   # cfl * R_star

	# Compare: if cfl*R_i > cfl*R_star, then R_star = R_i
	# Since cfl > 0, this is equivalent to R_i > R_star
	comisd	%xmm2, %xmm5   # compare R_i with R_star
	jle	.Lskip_update
	# R_i > R_star, update
	movsd	%xmm5, %xmm2    # R_star = R_i
.Lskip_update:

	# Next iteration
	incq	%rcx
	jmp	.Lloop

.Lafter_loop:
	# Check if R_star == 0
	pxor	%xmm0, %xmm0
	comisd	%xmm2, %xmm0   # compare R_star with 0.0
	jbe	.Lrstar_zero

	# result = cfl / R_star
	movsd	-16(%rbp), %xmm0  # cfl
	divsd	%xmm2, %xmm0    # cfl / R_star
	jmp	.Ldone

.Lrstar_zero:
	# Return DBL_MAX: 0x7FEFFFFFFFFFFFFF
	movq	$0x7FEFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm0
	unpcklpd	%xmm0, %xmm0   # broadcast to both halves

.Ldone:
	# Restore registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
