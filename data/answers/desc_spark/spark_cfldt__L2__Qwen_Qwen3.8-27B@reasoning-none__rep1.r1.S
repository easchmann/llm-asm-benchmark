	.text
	.globl spark_cfldt
	.type spark_cfldt, @function

# DBL_MAX = 0x7FEFFFFFFFFFFFFF
.LDBL_MAX:
	.quad 0x7FEFFFFFFFFFFFFF

# 1.0 = 0x3FF0000000000000
.Lone:
	.quad 0x3FF0000000000000

# 0.0 = 0x0000000000000000
.Lzero:
	.quad 0x0000000000000000

spark_cfldt:
	# Arguments (System V AMD64):
	# %rdi = n (long)
	# %rsi = q (const double *)
	# %edx, %r8, %r9 (first three integer args after rsi? No, n is rdi)
	# Actually: spark_cfldt(long n, const double *q, double dx, double cfl)
	# %rdi = n
	# %rsi = q
	# %edx = dx (as int? No, doubles are in XMM)
	# Wait, the calling convention: doubles go in %xmm0, %xmm1.
	# But integer args take %rdi, %rsi, %rdx, %rcx, %r8, %r9.
	# So:
	# %rdi = n
	# %rsi = q
	# %xmm0 = dx
	# %xmm1 = cfl

	# Save callee-saved registers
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

	# Save dx and cfl from xmm registers
	movsd	%xmm0, -8(%rbp)   # save dx
	movsd	%xmm1, -16(%rbp)  # save cfl

	# If n == 0, return DBL_MAX (though spec says n >= 1)
	cmpq	$0, %r14
	jne	.Lstart_loop

	# Load DBL_MAX
	movsd	.LDBL_MAX(%rip), %xmm0
	jmp	.Ldone

.Lstart_loop:
	# R_star = 0.0
	movsd	.Lzero(%rip), %xmm2   # R_star in xmm2

	# lambda = 1/dx
	movsd	-8(%rbp), %xmm3   # dx
	movsd	.Lone(%rip), %xmm0   # 1.0
	divsd	%xmm3, %xmm0       # 1.0 / dx = lambda
	# lambda is in xmm0, but we need to preserve it or reload each time
	# Let's keep lambda in a callee-saved register or recompute?
	# Actually, let's save lambda to stack or use a register we don't clobber.
	# We'll use %xmm3 for lambda now.
	movsd	%xmm0, %xmm3       # lambda in xmm3

	# Loop over cells
	movq	$0, %rcx           # i = 0
	movq	%r13, %r12         # base pointer q

.Lloop:
	cmpq	%r14, %rcx
	jae	.Lafter_loop

	# Cell i is at q + 8*7*i = q + 56*i
	movq	%rcx, %rax
	movq	$7, %rdx
	mulq	%rdx               # rax = 7*i
	shlq	$3, %rax           # rax = 56*i (bytes)
	lea	(%r12, %rax), %r15  # r15 = &q[7*i]

	# Load density (index 0), x-velocity (index 1), pressure (index 4), gamma (index 5)
	# rho = q[7*i + 0]
	movsd	0(%r15), %xmm4    # rho
	# u = q[7*i + 1]
	movsd	8(%r15), %xmm5    # u (x-velocity)
	# p = q[7*i + 4]
	movsd	32(%r15), %xmm6   # pressure
	# gamma = q[7*i + 5]
	movsd	40(%r15), %xmm7   # gamma

	# a_i^2 = gamma * p / rho
	mulsd	%xmm6, %xmm7      # gamma * p
	divsd	%xmm4, %xmm7      # (gamma * p) / rho = a_i^2

	# sqrt(a_i^2)
	sqrtsd	%xmm7, %xmm7    # sqrt(a_i^2) in xmm7

	# |u|: take absolute value of u
	movsd	%xmm5, %xmm8
	comisd	.Lzero(%rip), %xmm5   # compare u with 0.0
	jnl	.Lu_positive
	# u is negative, negate it
	xorpd	%xmm5, %xmm5     # flip sign bit
.Lu_positive:
	# Now xmm5 = |u|
	# s_i = |u| + sqrt(a_i^2)
	addsd	%xmm7, %xmm5     # s_i = |u| + sqrt(a_i^2)

	# R_i = s_i * lambda
	movsd	%xmm3, %xmm9      # lambda
	mulsd	%xmm9, %xmm5     # R_i = s_i * lambda

	# cfl * R_i
	movsd	-16(%rbp), %xmm9  # cfl
	mulsd	%xmm5, %xmm9     # cfl * R_i

	# cfl * R_star
	movsd	-16(%rbp), %xmm10 # cfl
	mulsd	%xmm2, %xmm10    # cfl * R_star

	# Compare: if cfl*R_i > cfl*R_star, then R_star = R_i
	# Since cfl > 0, this is equivalent to R_i > R_star
	comisd	%xmm2, %xmm5     # compare R_i with R_star
	jle	.Lskip_update
	# R_i > R_star, update
	movsd	%xmm5, %xmm2      # R_star = R_i
.Lskip_update:

	# Next iteration
	incq	%rcx
	jmp	.Lloop

.Lafter_loop:
	# Check if R_star == 0
	comisd	.Lzero(%rip), %xmm2   # compare R_star with 0.0
	jbe	.Lrstar_zero

	# result = cfl / R_star
	movsd	-16(%rbp), %xmm0  # cfl
	divsd	%xmm2, %xmm0      # cfl / R_star
	jmp	.Ldone

.Lrstar_zero:
	# Return DBL_MAX
	movsd	.LDBL_MAX(%rip), %xmm0

.Ldone:
	# Restore registers
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_cfldt, .-spark_cfldt
