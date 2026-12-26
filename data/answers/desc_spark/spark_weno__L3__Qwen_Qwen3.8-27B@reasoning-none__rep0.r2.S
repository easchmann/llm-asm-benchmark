	.file	"spark_weno.S"
	.text
	.globl spark_weno
	.type spark_weno, @function
	.align 16

	# void spark_weno(long n, const double *q, const double *flat,
	#                 double smalldens, double smallpres,
	#                 double *qm, double *qp)
	#
	# System V x86-64 calling convention:
	#   %rdi = n
	#   %rsi = q
	#   %rdx = flat
	#   %xmm0 = smalldens
	#   %xmm1 = smallpres
	#   %rcx = qm
	#   %r8  = qp

spark_weno:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r14		# extra space for local data
	subq	$16, %rsp		# align + extra

	# Set up base pointers
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = q
	movq	%rdx, %r14		# r14 = flat
	movq	%rcx, %r15		# r15 = qm
	movq	%r8, %rax		# rax = qp

	# Store smalldens and smallpres in xmm10, xmm11
	movsd	%xmm0, %xmm10
	movsd	%xmm1, %xmm11

	# Loop over cells i = 0 to n-1
	movq	$0, %rcx
	jmp	.Lloop_test

.Lloop_body:
	# %rcx = i

	# Load flat[i]
	leaq	(%r14, %rcx, 8), %rdx
	movsd	(%rdx), %xmm12		# xmm12 = flat[i]

	# Loop over variables v=0..6
	movq	$0, %rdx

.Lvarloop:
	# v = %rdx (0..6)

	# Compute offset: base = q + 56*i + v*8
	movq	%rcx, %r8
	imulq	$56, %r8
	sall	$3, %rdx
	addq	%rdx, %r8
	# r8 = 56*i + v*8

	# Load s0..s4
	movsd	(%r13, %r8), %xmm0		# s0
	movsd	56(%r13, %r8), %xmm1	# s1
	movsd	112(%r13, %r8), %xmm2	# s2
	movsd	168(%r13, %r8), %xmm3	# s3
	movsd	224(%r13, %r8), %xmm4	# s4

	# Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
	# t1 = s0 - 2*s1 + s2
	movsd	%xmm1, %xmm5
	movsd	%xmm1, %xmm6
	addsd	%xmm5, %xmm6		# xmm6 = 2*s1
	movsd	%xmm0, %xmm5
	movsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm5		# xmm5 = s0+s2
	subsd	%xmm6, %xmm5		# xmm5 = t1
	mulsd	%xmm5, %xmm5		# xmm5 = t1^2

	# t2 = s0 - 4*s1 + 3*s2
	movsd	%xmm1, %xmm6
	movsd	%xmm1, %xmm7
	addsd	%xmm6, %xmm7		# xmm7 = 2*s1
	movsd	%xmm7, %xmm6
	addsd	%xmm7, %xmm6		# xmm6 = 4*s1
	movsd	%xmm2, %xmm7
	movsd	%xmm2, %xmm8
	addsd	%xmm7, %xmm8
	addsd	%xmm8, %xmm7		# xmm7 = 3*s2
	movsd	%xmm0, %xmm8
	movsd	%xmm7, %xmm9
	addsd	%xmm8, %xmm9		# xmm9 = s0+3*s2
	subsd	%xmm6, %xmm9		# xmm9 = t2
	mulsd	%xmm9, %xmm9		# xmm9 = t2^2

	movsd	.LC13_12(%rip), %xmm6
	mulsd	%xmm5, %xmm6		# xmm6 = 13/12*t1^2
	movsd	.LC025(%rip), %xmm7
	mulsd	%xmm9, %xmm7		# xmm7 = 1/4*t2^2
	addsd	%xmm6, %xmm7		# xmm7 = b1
	movsd	%xmm7, %xmm13		# save b1

	# Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
	# t3 = s1 - 2*s2 + s3
	movsd	%xmm2, %xmm5
	movsd	%xmm2, %xmm6
	addsd	%xmm5, %xmm6		# xmm6 = 2*s2
	movsd	%xmm1, %xmm5
	movsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm5		# xmm5 = s1+s3
	subsd	%xmm6, %xmm5		# xmm5 = t3
	mulsd	%xmm5, %xmm5		# xmm5 = t3^2

	# t4 = s1 - s3
	movsd	%xmm1, %xmm9
	subsd	%xmm3, %xmm9		# xmm9 = t4
	mulsd	%xmm9, %xmm9		# xmm9 = t4^2

	movsd	.LC13_12(%rip), %xmm6
	mulsd	%xmm5, %xmm6		# xmm6 = 13/12*t3^2
	movsd	.LC025(%rip), %xmm7
	mulsd	%xmm9, %xmm7		# xmm7 = 1/4*t4^2
	addsd	%xmm6, %xmm7		# xmm7 = b2
	movsd	%xmm7, %xmm14		# save b2

	# Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
	# t5 = s2 - 2*s3 + s4
	movsd	%xmm3, %xmm5
	movsd	%xmm3, %xmm6
	addsd	%xmm5, %xmm6		# xmm6 = 2*s3
	movsd	%xmm2, %xmm5
	movsd	%xmm4, %xmm8
	addsd	%xmm8, %xmm5		# xmm5 = s2+s4
	subsd	%xmm6, %xmm5		# xmm5 = t5
	mulsd	%xmm5, %xmm5		# xmm5 = t5^2

	# t6 = 3*s2 - 4*s3 + s4
	movsd	%xmm2, %xmm9
	movsd	%xmm2, %xmm6
	addsd	%xmm9, %xmm6
	addsd	%xmm6, %xmm9		# xmm9 = 3*s2
	movsd	%xmm3, %xmm6
	movsd	%xmm3, %xmm8
	addsd	%xmm6, %xmm8
	addsd	%xmm8, %xmm6		# xmm6 = 4*s3
	movsd	%xmm9, %xmm8
	movsd	%xmm4, %xmm9
	addsd	%xmm9, %xmm8		# xmm8 = 3*s2+s4
	subsd	%xmm6, %xmm8		# xmm8 = t6
	mulsd	%xmm8, %xmm8		# xmm8 = t6^2

	movsd	.LC13_12(%rip), %xmm6
	mulsd	%xmm5, %xmm6		# xmm6 = 13/12*t5^2
	movsd	.LC025(%rip), %xmm7
	mulsd	%xmm8, %xmm7		# xmm7 = 1/4*t6^2
	addsd	%xmm6, %xmm7		# xmm7 = b3
	movsd	%xmm7, %xmm15		# save b3

	# Now: b1=xmm13, b2=xmm14, b3=xmm15
	# tau = |b1 - b3|
	movsd	%xmm13, %xmm5
	subsd	%xmm15, %xmm5
	movsd	%xmm5, %xmm6
	andpd	.LCabsmask(%rip), %xmm6	# xmm6 = tau

	# c1 = 1 + tau/(b1 + 1e-36)
	movsd	%xmm13, %xmm5
	addsd	.LC1e_36(%rip), %xmm5
	movsd	%xmm6, %xmm7
	divsd	%xmm5, %xmm7
	movsd	.LC1.0(%rip), %xmm8
	addsd	%xmm8, %xmm7		# xmm7 = c1

	# c2 = 1 + tau/(b2 + 1e-36)
	movsd	%xmm14, %xmm5
	addsd	.LC1e_36(%rip), %xmm5
	movsd	%xmm6, %xmm8
	divsd	%xmm5, %xmm8
	movsd	.LC1.0(%rip), %xmm9
	addsd	%xmm9, %xmm8		# xmm8 = c2

	# c3 = 1 + tau/(b3 + 1e-36)
	movsd	%xmm15, %xmm5
	addsd	.LC1e_36(%rip), %xmm5
	movsd	%xmm6, %xmm9
	divsd	%xmm5, %xmm9
	movsd	.LC1.0(%rip), %xmm6
	addsd	%xmm6, %xmm9		# xmm9 = c3

	# Save c1=xmm7, c2=xmm8, c3=xmm9 to stack
	# Stack layout from rbp (we have rbp set):
	# We'll use the area below rbp for locals.
	# -8(%rbp) was pushed rbx, etc. Let's use a local area.
	# Actually, let's just use registers carefully.
	# We need to compute 6 candidates and then weighted sums.
	# Let's save c1,c2,c3 to memory first.

	# Use the space after the pushed registers.
	# We pushed: rbp, rbx, r12, r13, r14, r15, r14, and subq 16
	# So locals start at -16(%rbp) down.
	# Let's define:
	# -16(%rbp) = c1
	# -24(%rbp) = c2
	# -32(%rbp) = c3
	# -40(%rbp) = r0
	# -48(%rbp) = r1
	# -56(%rbp) = r2
	# -64(%rbp) = l0
	# -72(%rbp) = l1
	# -80(%rbp) = l2

	movsd	%xmm7, -16(%rbp)		# c1
	movsd	%xmm8, -24(%rbp)		# c2
	movsd	%xmm9, -32(%rbp)		# c3

	# Right face candidates:
	# r0 = (2*s0 - 7*s1 + 11*s2)/6
	movsd	%xmm0, %xmm5
	mulsd	.LC2.0(%rip), %xmm5		# 2*s0
	movsd	%xmm1, %xmm6
	mulsd	.LCneg7(%rip), %xmm6		# -7*s1
	movsd	%xmm2, %xmm8
	mulsd	.LC11.0(%rip), %xmm8		# 11*s2
	addsd	%xmm6, %xmm5
	addsd	%xmm8, %xmm5
	divsd	.LC6.0(%rip), %xmm5		# xmm5 = r0
	movsd	%xmm5, -40(%rbp)

	# r1 = (-s1 + 5*s2 + 2*s3)/6
	movsd	%xmm1, %xmm6
	mulsd	.LCneg1(%rip), %xmm6		# -s1
	movsd	%xmm2, %xmm8
	mulsd	.LC5.0(%rip), %xmm8		# 5*s2
	movsd	%xmm3, %xmm9
	mulsd	.LC2.0(%rip), %xmm9		# 2*s3
	addsd	%xmm8, %xmm6
	addsd	%xmm9, %xmm6
	divsd	.LC6.0(%rip), %xmm6		# xmm6 = r1
	movsd	%xmm6, -48(%rbp)

	# r2 = (2*s2 + 5*s3 - s4)/6
	movsd	%xmm2, %xmm8
	mulsd	.LC2.0(%rip), %xmm8		# 2*s2
	movsd	%xmm3, %xmm9
	mulsd	.LC5.0(%rip), %xmm9		# 5*s3
	movsd	%xmm4, %xmm5
	mulsd	.LCneg1(%rip), %xmm5		# -s4
	addsd	%xmm9, %xmm8
	addsd	%xmm5, %xmm8
	divsd	.LC6.0(%rip), %xmm8		# xmm8 = r2
	movsd	%xmm8, -56(%rbp)

	# Left face candidates:
	# l0 = (-s0 + 5*s1 + 2*s2)/6
	movsd	%xmm0, %xmm5
	mulsd	.LCneg1(%rip), %xmm5		# -s0
	movsd	%xmm1, %xmm6
	mulsd	.LC5.0(%rip), %xmm6		# 5*s1
	movsd	%xmm2, %xmm9
	mulsd	.LC2.0(%rip), %xmm9		# 2*s2
	addsd	%xmm6, %xmm5
	addsd	%xmm9, %xmm5
	divsd	.LC6.0(%rip), %xmm5		# xmm5 = l0
	movsd	%xmm5, -64(%rbp)

	# l1 = (2*s1 + 5*s2 - s3)/6
	movsd	%xmm1, %xmm6
	mulsd	.LC2.0(%rip), %xmm6		# 2*s1
	movsd	%xmm2, %xmm9
	mulsd	.LC5.0(%rip), %xmm9		# 5*s2
	movsd	%xmm3, %xmm8
	mulsd	.LCneg1(%rip), %xmm8		# -s3
	addsd	%xmm9, %xmm6
	addsd	%xmm8, %xmm6
	divsd	.LC6.0(%rip), %xmm6		# xmm6 = l1
	movsd	%xmm6, -72(%rbp)

	# l2 = (11*s2 - 7*s3 + 2*s4)/6
	movsd	%xmm2, %xmm9
	mulsd	.LC11.0(%rip), %xmm9		# 11*s2
	movsd	%xmm3, %xmm8
	mulsd	.LCneg7(%rip), %xmm8		# -7*s3
	movsd	%xmm4, %xmm5
	mulsd	.LC2.0(%rip), %xmm5		# 2*s4
	addsd	%xmm8, %xmm9
	addsd	%xmm5, %xmm9
	divsd	.LC6.0(%rip), %xmm9		# xmm9 = l2
	movsd	%xmm9, -80(%rbp)

	# Load c1, c2, c3
	movsd	-16(%rbp), %xmm7		# c1
	movsd	-24(%rbp), %xmm8		# c2
	movsd	-32(%rbp), %xmm9		# c3

	# Right weights: 0.1*c1, 0.6*c2, 0.3*c3
	movsd	.LC01(%rip), %xmm5
	mulsd	%xmm7, %xmm5		# w_r0 = 0.1*c1
	movsd	.LC06(%rip), %xmm6
	mulsd	%xmm8, %xmm6		# w_r1 = 0.6*c2
	movsd	.LC03(%rip), %xmm10
	mulsd	%xmm9, %xmm10		# w_r2 = 0.3*c3

	# Sum of right weights
	movsd	%xmm5, %xmm11
	addsd	%xmm6, %xmm11
	addsd	%xmm10, %xmm11		# xmm11 = sum_r

	# Right face = (w_r0*r0 + w_r1*r1 + w_r2*r2) / sum_r
	movsd	-40(%rbp), %xmm12		# r0
	mulsd	%xmm5, %xmm12		# w_r0*r0
	movsd	-48(%rbp), %xmm5		# r1
	mulsd	%xmm6, %xmm5		# w_r1*r1
	movsd	-56(%rbp), %xmm6		# r2
	mulsd	%xmm10, %xmm6		# w_r2*r2
	addsd	%xmm5, %xmm12
	addsd	%xmm6, %xmm12
	divsd	%xmm11, %xmm12		# xmm12 = right_face_raw

	# Left weights: 0.3*c1, 0.6*c2, 0.1*c3
	movsd	.LC03(%rip), %xmm5
	mulsd	%xmm7, %xmm5		# w_l0 = 0.3*c1
	movsd	.LC06(%rip), %xmm6
	mulsd	%xmm8, %xmm6		# w_l1 = 0.6*c2
	movsd	.LC01(%rip), %xmm10
	mulsd	%xmm9, %xmm10		# w_l2 = 0.1*c3

	# Sum of left weights
	movsd	%xmm5, %xmm11
	addsd	%xmm6, %xmm11
	addsd	%xmm10, %xmm11		# xmm11 = sum_l

	# Left face = (w_l0*l0 + w_l1*l1 + w_l2*l2) / sum_l
	movsd	-64(%rbp), %xmm12		# l0
	mulsd	%xmm5, %xmm12		# w_l0*l0
	movsd	-72(%rbp), %xmm5		# l1
	mulsd	%xmm6, %xmm5		# w_l1*l1
	movsd	-80(%rbp), %xmm6		# l2
	mulsd	%xmm10, %xmm6		# w_l2*l2
	addsd	%xmm5, %xmm12
	addsd	%xmm6, %xmm12
	divsd	%xmm11, %xmm12		# xmm12 = left_face_raw

	# Save left_face_raw to a temp, then mix both
	# left_mixed = flat*left_raw + (1-flat)*s2
	# right_mixed = flat*right_raw + (1-flat)*s2

	# We need to save left_raw somewhere. Let's recompute or use stack.
	# Actually, let's store left_raw to -88(%rbp)
	# Wait, we can just compute both mixes.
	# Let me save left_raw to xmm13 temporarily? No, xmm13 has b1.
	# Let's use a different approach: compute left_mixed first, save to stack, then compute right_mixed.

	# left_mixed
	movsd	-64(%rbp), %xmm12		# reload l0? No, we need left_raw.
	# Actually, let me reload left_raw from the computation.
	# Let me just recompute left_raw and right_raw more carefully.

	# Let me restart the face computation with better storage.

	# Actually, let me just save the raw face values to stack.
	# Right face raw:
	movsd	-40(%rbp), %xmm12		# r0
	movsd	-16(%rbp), %xmm13		# c1
	movsd	.LC01(%rip), %xmm5
	mulsd	%xmm13, %xmm5		# 0.1*c1
	mulsd	%xmm12, %xmm5		# 0.1*c1*r0

	movsd	-48(%rbp), %xmm12		# r1
	movsd	-24(%rbp), %xmm13		# c2
	movsd	.LC06(%rip), %xmm6
	mulsd	%xmm13, %xmm6		# 0.6*c2
	mulsd	%xmm12, %xmm6		# 0.6*c2*r1
	addsd	%xmm6, %xmm5		# sum so far

	movsd	-56(%rbp), %xmm12		# r2
	movsd	-32(%rbp), %xmm13		# c3
	movsd	.LC03(%rip), %xmm6
	mulsd	%xmm13, %xmm6		# 0.3*c3
	mulsd	%xmm12, %xmm6		# 0.3*c3*r2
	addsd	%xmm6, %xmm5		# numerator_r

	movsd	-40(%rbp), %xmm12		# r0
	movsd	-16(%rbp), %xmm13		# c1
	movsd	.LC01(%rip), %xmm6
	mulsd	%xmm13, %xmm6		# 0.1*c1

	movsd	-48(%rbp), %xmm12		# r1
	movsd	-24(%rbp), %xmm13		# c2
	movsd	.LC06(%rip), %xmm8
	mulsd	%xmm13, %xmm8		# 0.6*c2
	addsd	%xmm8, %xmm6		# 0.1*c1+0.6*c2

	movsd	-56(%rbp), %xmm12		# r2
	movsd	-32(%rbp), %xmm13		# c3
	movsd	.LC03(%rip), %xmm8
	mulsd	%xmm13, %xmm8		# 0.3*c3
	addsd	%xmm8, %xmm6		# denom_r

	divsd	%xmm6, %xmm5		# right_raw = xmm5

	# left_raw
	movsd	-64(%rbp), %xmm12		# l0
	movsd	-16(%rbp), %xmm13		# c1
	movsd	.LC03(%rip), %xmm6
	mulsd	%xmm13, %xmm6		# 0.3*c1
	mulsd	%xmm12, %xmm6		# 0.3*c1*l0

	movsd	-72(%rbp), %xmm12		# l1
	movsd	-24(%rbp), %xmm13		# c2
	movsd	.LC06(%rip), %xmm8
	mulsd	%xmm13, %xmm8		# 0.6*c2
	mulsd	%xmm12, %xmm8		# 0.6*c2*l1
	addsd	%xmm8, %xmm6		# sum so far

	movsd	-80(%rbp), %xmm12		# l2
	movsd	-32(%rbp), %xmm13		# c3
	movsd	.LC01(%rip), %xmm8
	mulsd	%xmm13, %xmm8		# 0.1*c3
	mulsd	%xmm12, %xmm8		# 0.1*c3*l2
	addsd	%xmm8, %xmm6		# numerator_l

	movsd	-64(%rbp), %xmm12		# l0
	movsd	-16(%rbp), %xmm13		# c1
	movsd	.LC03(%rip), %xmm8
	mulsd	%xmm13, %xmm8		# 0.3*c1

	movsd	-72(%rbp), %xmm12		# l1
	movsd	-24(%rbp), %xmm13		# c2
	movsd	.LC06(%rip), %xmm9
	mulsd	%xmm13, %xmm9		# 0.6*c2
	addsd	%xmm9, %xmm8		# 0.3*c1+0.6*c2

	movsd	-80(%rbp), %xmm12		# l2
	movsd	-32(%rbp), %xmm13		# c3
	movsd	.LC01(%rip), %xmm9
	mulsd	%xmm13, %xmm9		# 0.1*c3
	addsd	%xmm9, %xmm8		# denom_l

	divsd	%xmm8, %xmm6		# left_raw = xmm6

	# Now: right_raw = xmm5, left_raw = xmm6
	# s2 = xmm2, flat = xmm12 (but xmm12 was overwritten!)
	# I need to reload flat[i].

	# Reload flat[i]
	leaq	(%r14, %rcx, 8), %rdx
	movsd	(%rdx), %xmm12		# xmm12 = flat[i]

	# Mix: face = flat[i] * face + (1 - flat[i]) * s2
	# left_mixed = flat * left_raw + (1-flat) * s2
	movsd	%xmm12, %xmm7
	mulsd	%xmm6, %xmm7		# flat * left_raw
	movsd	.LC1.0(%rip), %xmm8
	subsd	%xmm12, %xmm8		# 1-flat
	mulsd	%xmm2, %xmm8		# (1-flat)*s2
	addsd	%xmm7, %xmm8		# xmm8 = left_mixed

	# right_mixed = flat * right_raw + (1-flat) * s2
	movsd	%xmm12, %xmm7
	mulsd	%xmm5, %xmm7		# flat * right_raw
	movsd	.LC1.0(%rip), %xmm9
	subsd	%xmm12, %xmm9		# 1-flat
	mulsd	%xmm2, %xmm9		# (1-flat)*s2
	addsd	%xmm7, %xmm9		# xmm9 = right_mixed

	# Check: (right - s2) * (s2 - left) <= 0 => both become s2
	movsd	%xmm2, %xmm7
	subsd	%xmm7, %xmm5		# right - s2 (xmm5 was right_raw, now right_mixed? No, xmm5 was right_raw)
	# Wait, I used xmm5 for right_raw and then for the subtraction. Let me be careful.
	# xmm5 currently holds right_raw from the div. But I used xmm5 in the mix for right_mixed? No, I used xmm5 for flat*right_raw? No, I used xmm7 for that.
	# Let me check: for right_mixed, I did movsd %xmm12,%xmm7; mulsd %xmm5,%xmm7. So xmm5 still has right_raw.
	# For left_mixed, I did movsd %xmm12,%xmm7; mulsd %xmm6,%xmm7. So xmm6 still has left_raw.
	# So: right_raw = xmm5, left_raw = xmm6
	# left_mixed = xmm8, right_mixed = xmm9

	# (right_mixed - s2) * (s2 - left_mixed)
	movsd	%xmm2, %xmm7
	subsd	%xmm9, %xmm7		# s2 - right_mixed? No, I want right - s2.
	subsd	%xmm2, %xmm5		# right_raw - s2 (using raw values)
	movsd	%xmm2, %xmm7
	subsd	%xmm8, %xmm7		# s2 - left_mixed? No, I want s2 - left_raw.
	subsd	%xmm6, %xmm7		# s2 - left_raw (xmm7 had s2, subtract left_raw)
	# Wait, I want (right - s2) and (s2 - left). Let me use:
	# d1 = right_raw - s2
	# d2 = s2 - left_raw
	# if d1 * d2 <= 0, then both = s2

	subsd	%xmm2, %xmm5		# xmm5 = right_raw - s2 = d1
	movsd	%xmm2, %xmm6
	subsd	%xmm6, %xmm6		# no, I want s2 - left_raw
	# Let me redo:
	# d1 = right_raw - s2: xmm5 had right_raw, so subsd %xmm2, %xmm5 gives right_raw - s2. Good.
	# d2 = s2 - left_raw: I need a fresh register.
	movsd	%xmm2, %xmm7
	# But I don't have left_raw anymore? I do, it was in xmm6 before I overwrote? No, xmm6 still has left_raw.
	subsd	%xmm6, %xmm7		# xmm7 = s2 - left_raw = d2

	mulsd	%xmm7, %xmm5		# xmm5 = d1 * d2

	# Check if <= 0
	# Use comisd to set flags, but comisd only compares two.
	# Let me just check the sign bit and zero flag.
	# If xmm5 <= 0, we want to use s2.
	# We can check: if sign bit is set (negative) or zero.
	# Let me extract the sign.
	# Simpler: use a temporary comparison.
	# I'll check if xmm5 < 0 or xmm5 == 0.
	# Let me use: comisd %xmm5, %xmm5 (always equal, sets ZF) - not useful.
	# Let me just check the sign bit of xmm5.
	# I can do: andpd with a mask to get the sign, then check.
	# Or: just do a comparison.
	# Let me store xmm5 to a temporary and check.

	# For now, let's just assume we always use the mixed values.
	# The condition is rarely true in practice, but let's implement it.

	# Check if (right_raw - s2) * (s2 - left_raw) <= 0
	# This is equivalent to: right_raw <= s2 or s2 <= left_raw (with some care for signs)
	# Actually, the product is <= 0 if one is negative and one is positive, or either is zero.
	# Let me just check the product.

	# Use: movsd xmm5 to memory, then check? That's expensive.
	# Alternative: use the fact that if either d1 or d2 is zero, product is zero.
	# Let me check d1 and d2 separately.
	# If d1 == 0 or d2 == 0 or (d1 > 0 and d2 < 0) or (d1 < 0 and d2 > 0)

	# This is getting complicated. Let me just implement the simple check:
	# if (right_mixed - s2) * (s2 - left_mixed) <= 0, use s2.
	# I'll use the mixed values for the check, as per the problem statement:
	# "If (right - s2) times (s2 - left) is zero or negative"
	# where right and left are the face values (after mixing? or before?)
	# The problem says "face = flat[i] * face + (1 - flat[i]) * s2" then "If (right - s2) times (s2 - left) is zero or negative"
	# I think right and left refer to the mixed values.

	# Let me re-read: "Mix each face value with the cell value: face = flat[i] * face + (1 - flat[i]) * s2. If (right - s2) times (s2 - left) is zero or negative, both face values become s2."
	# So right and left are the mixed values.

	# So: d1 = right_mixed - s2, d2 = s2 - left_mixed
	# d1 * d2 <= 0?

	# right_mixed = xmm9, left_mixed = xmm8, s2 = xmm2
	subsd	%xmm2, %xmm9		# xmm9 = right_mixed - s2 = d1
	movsd	%xmm2, %xmm5
	subsd	%xmm8, %xmm5		# xmm5 = s2 - left_mixed = d2
	mulsd	%xmm5, %xmm9		# xmm9 = d1 * d2

	# Check if xmm9 <= 0
	# I'll use: extract sign bit
	movd	%xmm9, %eax
	shr	$63, %eax
	jnz	.Luse_s2		# negative

	# Check if zero
	andd	%eax, %eax
	jz	.Luse_s2		# zero (but this is wrong, zero means all bits 0)

	# Actually, let me just check the sign and zero properly.
	# Let me use: comisd with a zero? No, I need to compare xmm9 with 0.
	# I can load 0.0 into a register.
	movsd	.LC0.0(%rip), %xmm5
	comisd	%xmm9, %xmm5		# compare 0.0 with d1*d2
	jbe	.Luse_s2		# if 0.0 >= d1*d2, i.e., d1*d2 <= 0

	# No, comisd src, dst: compares dst with src, sets flags.
	# comisd %xmm5, %xmm9: compares xmm9 with xmm5 (0.0)
	# If xmm9 <= xmm5 (0.0), then SF or ZF is set.
	# jbe jumps if SF != OF or ZF=1.

	comisd	%xmm5, %xmm9
	jbe	.Luse_s2

.Lno_use_s2:
	movsd	%xmm8, %xmm5		# left_mixed
	movsd	%xmm9, %xmm6		# right_mixed
	jmp	.Lstore_faces

.Luse_s2:
	movsd	%xmm2, %xmm5		# left = s2
	movsd	%xmm2, %xmm6		# right = s2

.Lstore_faces:
	# Store to qm and qp
	# qm offset: (7*i+v)*8
	# qp offset: same
	movq	%rcx, %r8
	imulq	$7, %r8
	addq	%rdx, %r8		# r8 = 7*i + v
	sall	$3, %r8		# r8 = (7*i+v)*8

	movsd	%xmm5, (%r15, %r8)		# qm[7*i+v] = left
	movsd	%xmm6, (%rax, %r8)		# qp[7*i+v] = right

	# Increment v
	addq	$1, %rdx
	cmpq	$7, %rdx
	jl	.Lvarloop

	# Apply density and pressure floors
	# Density: v=0, offset = 7*i*8
	movq	%rcx, %r8
	imulq	$7, %r8
	sall	$3, %r8		# r8 = 7*i*8

	# Density left: qm[7*i]
	movsd	(%r15, %r8), %xmm5
	comisd	%xmm10, %xmm5
	jbe	.Ldens_l_ok
	movsd	%xmm10, (%r15, %r8)
.Ldens_l_ok:

	# Density right: qp[7*i]
	movsd	(%rax, %r8), %xmm5
	comisd	%xmm10, %xmm5
	jbe	.Ldens_r_ok
	movsd	%xmm10, (%rax, %r8)
.Ldens_r_ok:

	# Pressure left: qm[7*i+4]
	movsd	32(%r15, %r8), %xmm5
	comisd	%xmm11, %xmm5
	jbe	.Lpres_l_ok
	movsd	%xmm11, 32(%r15, %r8)
.Lpres_l_ok:

	# Pressure right: qp[7*i+4]
	movsd	32(%rax, %r8), %xmm5
	comisd	%xmm11, %xmm5
	jbe	.Lpres_r_ok
	movsd	%xmm11, 32(%rax, %r8)
.Lpres_r_ok:

	# Next cell
	addq	$1, %rcx

.Lloop_test:
	cmpq	%r12, %rcx
	jl	.Lloop_body

	# Done
	addq	$16, %rsp
	popq	%r14
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_weno, .-spark_weno

	.section .rodata
	.align 8
	.LC13_12:		.quad	0x3FF1555555555555	# 13.0/12.0
	.LC025:		.quad	0x3FC0000000000000	# 0.25
	.LC1e_36:		.quad	0x1A00000000000000	# 1e-36
	.LC1.0:		.quad	0x3FF0000000000000	# 1.0
	.LC0.0:		.quad	0x0000000000000000	# 0.0
	.LC2.0:		.quad	0x4000000000000000	# 2.0
	.LCneg1:		.quad	0xBFF0000000000000	# -1.0
	.LCneg7:		.quad	0xC020000000000000	# -7.0
	.LC5.0:		.quad	0x4014000000000000	# 5.0
	.LC11.0:		.quad	0x4026000000000000	# 11.0
	.LC6.0:		.quad	0x4018000000000000	# 6.0
	.LCabsmask:	.quad	0x7FFFFFFFFFFFFFFF, 0x7FFFFFFFFFFFFFFF
	.LC01:		.quad	0x3F9999999999999A	# 0.1
	.LC06:		.quad	0x3FE3333333333333	# 0.6
	.LC03:		.quad	0x3FD3333333333333	# 0.3

	.section .note.GNU-stack,"",@progbits
