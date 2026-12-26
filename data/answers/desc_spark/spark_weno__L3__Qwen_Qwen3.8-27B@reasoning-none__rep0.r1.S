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

	# Set up base pointers
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = q
	movq	%rdx, %r14		# r14 = flat
	movq	%rcx, %r15		# r15 = qm
	movq	%r8, %rax		# rax = qp

	# Store smalldens and smallpres in xmm10, xmm11
	movap	%xmm0, %xmm10
	movap	%xmm1, %xmm11

	# Loop over cells i = 0 to n-1
	movq	$0, %rcx
	jmp	.Lloop_test

.Lloop_body:
	# %rcx = i

	# Load flat[i]
	leaq	(%r14, %rcx, 8), %rdx
	movsd	(%rdx), %xmm12		# xmm12 = flat[i]

	# Compute base pointer in q for cell i-2:
	# q offset = 7*(i-2+2)*8 + v*8 = 56*i + v*8
	# We'll compute q_base = r13 + 56*i for each variable
	# But since we loop over 7 variables, let's precompute the 5 values
	# Actually, let's just loop over variables v=0..6

	movq	$0, %rdx		# ddx = v

.Lvarloop:
	# v = %rdx (0..6)

	# Compute offset for s0..s4
	# s0 = q[7*i + v] => offset from q = 56*i + v*8
	# s1 = q[7*i+7 + v] => 56*i + 56 + v*8
	# s2 = q[7*i+14 + v] => 56*i + 112 + v*8
	# s3 = q[7*i+21 + v] => 56*i + 168 + v*8
	# s4 = q[7*i+28 + v] => 56*i + 224 + v*8

	# Compute 56*i
	movq	%rcx, %r8
	imulq	$56, %r8		# r8 = 56*i

	# Load s0..s4
	movq	%rdx, %r9
	sall	$3, %r9		# r9 = v*8

	movsd	(%r13, %r8, 1, %r9), %xmm0		# s0
	movsd	56(%r13, %r8, 1, %r9), %xmm1	# s1
	movsd	112(%r13, %r8, 1, %r9), %xmm2	# s2
	movsd	168(%r13, %r8, 1, %r9), %xmm3	# s3
	movsd	224(%r13, %r8, 1, %r9), %xmm4	# s4

	# Compute b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
	# t1 = s0 - 2*s1 + s2
	movsd	%xmm1, %xmm5
	movsd	%xmm1, %xmm6
	addsd	%xmm5, %xmm6		# xmm6 = 2*s1
	movsd	%xmm0, %xmm5
	movsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm5		# xmm5 = s0 + s2
	subsd	%xmm6, %xmm5		# xmm5 = s0 - 2*s1 + s2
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
	addsd	%xmm8, %xmm9		# xmm9 = s0 + 3*s2
	subsd	%xmm6, %xmm9		# xmm9 = s0 - 4*s1 + 3*s2
	mulsd	%xmm9, %xmm9		# xmm9 = t2^2

	# b1 = 13/12 * t1^2 + 1/4 * t2^2
	movsd	.LC13_12(%rip), %xmm5
	mulsd	%xmm5, %xmm5		# wait, xmm5 has t1^2... let me rename
	# Actually xmm5 = t1^2, xmm9 = t2^2
	# Let me use different registers

	# Recompute b1 properly
	movsd	.LC13_12(%rip), %xmm6
	mulsd	%xmm5, %xmm6		# xmm6 = 13/12 * t1^2
	movsd	.LC025(%rip), %xmm7
	mulsd	%xmm9, %xmm7		# xmm7 = 1/4 * t2^2
	addsd	%xmm6, %xmm7		# xmm7 = b1

	# Compute b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
	# t3 = s1 - 2*s2 + s3
	movsd	%xmm2, %xmm5
	movsd	%xmm2, %xmm6
	addsd	%xmm5, %xmm6		# xmm6 = 2*s2
	movsd	%xmm1, %xmm5
	movsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm5		# xmm5 = s1 + s3
	subsd	%xmm6, %xmm5		# xmm5 = s1 - 2*s2 + s3
	mulsd	%xmm5, %xmm5		# xmm5 = t3^2

	# t4 = s1 - s3
	movsd	%xmm1, %xmm9
	subsd	%xmm3, %xmm9		# xmm9 = s1 - s3
	mulsd	%xmm9, %xmm9		# xmm9 = t4^2

	movsd	.LC13_12(%rip), %xmm6
	mulsd	%xmm5, %xmm6		# xmm6 = 13/12 * t3^2
	movsd	.LC025(%rip), %xmm8
	mulsd	%xmm9, %xmm8		# xmm8 = 1/4 * t4^2
	addsd	%xmm6, %xmm8		# xmm8 = b2

	# Compute b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
	# t5 = s2 - 2*s3 + s4
	movsd	%xmm3, %xmm5
	movsd	%xmm3, %xmm6
	addsd	%xmm5, %xmm6		# xmm6 = 2*s3
	movsd	%xmm2, %xmm5
	movsd	%xmm4, %xmm8
	addsd	%xmm8, %xmm5		# xmm5 = s2 + s4
	subsd	%xmm6, %xmm5		# xmm5 = s2 - 2*s3 + s4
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
	addsd	%xmm9, %xmm8		# xmm8 = 3*s2 + s4
	subsd	%xmm6, %xmm8		# xmm8 = 3*s2 - 4*s3 + s4
	mulsd	%xmm8, %xmm8		# xmm8 = t6^2

	movsd	.LC13_12(%rip), %xmm6
	mulsd	%xmm5, %xmm6		# xmm6 = 13/12 * t5^2
	movsd	.LC025(%rip), %xmm9
	mulsd	%xmm8, %xmm9		# xmm9 = 1/4 * t6^2
	addsd	%xmm6, %xmm9		# xmm9 = b3

	# So: b1 = xmm7, b2 = xmm8, b3 = xmm9

	# tau = |b1 - b3|
	movsd	%xmm7, %xmm5
	subsd	%xmm9, %xmm5		# xmm5 = b1 - b3
	# Absolute value
	movap	%xmm5, %xmm6
	andpd	.LCabsmask(%rip), %xmm6	# xmm6 = |b1-b3| = tau

	# c1 = 1 + tau/(b1 + 1e-36)
	movsd	%xmm7, %xmm5
	addsd	.LC1e_36(%rip), %xmm5	# xmm5 = b1 + 1e-36
	movsd	%xmm6, %xmm8
	divsd	%xmm5, %xmm8		# xmm8 = tau/(b1+1e-36)
	movsd	.LC1.0(%rip), %xmm9
	addsd	%xmm9, %xmm8		# xmm8 = c1

	# c2 = 1 + tau/(b2 + 1e-36)
	movsd	%xmm8, %xmm5		# wait, xmm8 is now c1, I need b2
	# I lost b2. Let me save b1, b2, b3 earlier.

	# Let me redo this. I'll save b1, b2, b3 to stack or use more regs.
	# b1 was in xmm7, b2 in xmm8, b3 in xmm9. But I overwrote xmm8 and xmm9.
	# Let me save them first.

	# Actually, let me restructure. After computing b1, b2, b3, save them.

	# Let me restart the b computation with better register management.

	# I'll use xmm13, xmm14, xmm15 for b1, b2, b3.

	# b1
	movsd	.LC13_12(%rip), %xmm5
	mulsd	%xmm5, %xmm5		# No wait, I need t1^2 first

	# OK let me be very careful. Let me use xmm13, xmm14, xmm15 for b1, b2, b3.

	# Compute t1^2 and t2^2 for b1
	movsd	%xmm1, %xmm5
	movsd	%xmm1, %xmm6
	addsd	%xmm5, %xmm6		# xmm6 = 2*s1
	movsd	%xmm0, %xmm5
	movsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm5		# xmm5 = s0+s2
	subsd	%xmm6, %xmm5		# xmm5 = t1
	mulsd	%xmm5, %xmm5		# xmm5 = t1^2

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
	movap	%xmm7, %xmm13		# save b1

	# b2
	movsd	%xmm2, %xmm5
	movsd	%xmm2, %xmm6
	addsd	%xmm5, %xmm6		# xmm6 = 2*s2
	movsd	%xmm1, %xmm5
	movsd	%xmm3, %xmm8
	addsd	%xmm8, %xmm5		# xmm5 = s1+s3
	subsd	%xmm6, %xmm5		# xmm5 = t3
	mulsd	%xmm5, %xmm5		# xmm5 = t3^2

	movsd	%xmm1, %xmm9
	subsd	%xmm3, %xmm9		# xmm9 = t4
	mulsd	%xmm9, %xmm9		# xmm9 = t4^2

	movsd	.LC13_12(%rip), %xmm6
	mulsd	%xmm5, %xmm6		# xmm6 = 13/12*t3^2
	movsd	.LC025(%rip), %xmm7
	mulsd	%xmm9, %xmm7		# xmm7 = 1/4*t4^2
	addsd	%xmm6, %xmm7		# xmm7 = b2
	movap	%xmm7, %xmm14		# save b2

	# b3
	movsd	%xmm3, %xmm5
	movsd	%xmm3, %xmm6
	addsd	%xmm5, %xmm6		# xmm6 = 2*s3
	movsd	%xmm2, %xmm5
	movsd	%xmm4, %xmm8
	addsd	%xmm8, %xmm5		# xmm5 = s2+s4
	subsd	%xmm6, %xmm5		# xmm5 = t5
	mulsd	%xmm5, %xmm5		# xmm5 = t5^2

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
	movap	%xmm7, %xmm15		# save b3

	# Now: b1=xmm13, b2=xmm14, b3=xmm15
	# tau = |b1 - b3|
	movsd	%xmm13, %xmm5
	subsd	%xmm15, %xmm5
	movap	%xmm5, %xmm6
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

	# Save c1=xmm7, c2=xmm8, c3=xmm9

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

	# So: r0=xmm5, r1=xmm6, r2=xmm8, l0=xmm5(overwritten!), ...
	# I overwrote things. Let me save them.

	# Let me save all candidates:
	# r0, r1, r2, l0, l1, l2
	# I'll use xmm10-xmm15 for these, but xmm10, xmm11 have smalldens, smallpres.
	# Let me save smalldens, smallpres to stack first.

	# Actually, let me save the candidates to stack.
	# Stack layout (from -8(%rbp)):
	# -8: smalldens
	# -16: smallpres
	# -24: r0
	# -32: r1
	# -40: r2
	# -48: l0
	# -56: l1
	# -64: l2

	movsd	-8(%rbp), %xmm10		# reload smalldens
	movsd	-16(%rbp), %xmm11	# reload smallpres

	# Save candidates
	movsd	%xmm5, -24(%rbp)		# r0
	movsd	%xmm6, -32(%rbp)		# r1
	movsd	%xmm8, -40(%rbp)		# r2
	movsd	%xmm5, -48(%rbp)		# l0 (wait, xmm5 was overwritten)

	# I need to recompute. This is getting messy. Let me use a cleaner approach.

	# Let me save c1, c2, c3 to stack and recompute candidates.

	# Save c1, c2, c3
	movsd	%xmm7, -72(%rbp)		# c1
	movsd	%xmm8, -80(%rbp)		# c2
	movsd	%xmm9, -88(%rbp)		# c3

	# Recompute r0, r1, r2
	movsd	%xmm0, %xmm5
	mulsd	.LC2.0(%rip), %xmm5
	movsd	%xmm1, %xmm6
	mulsd	.LCneg7(%rip), %xmm6
	movsd	%xmm2, %xmm8
	mulsd	.LC11.0(%rip), %xmm8
	addsd	%xmm6, %xmm5
	addsd	%xmm8, %xmm5
	divsd	.LC6.0(%rip), %xmm5
	movsd	%xmm5, -96(%rbp)		# r0

	movsd	%xmm1, %xmm6
	mulsd	.LCneg1(%rip), %xmm6
	movsd	%xmm2, %xmm8
	mulsd	.LC5.0(%rip), %xmm8
	movsd	%xmm3, %xmm9
	mulsd	.LC2.0(%rip), %xmm9
	addsd	%xmm8, %xmm6
	addsd	%xmm9, %xmm6
	divsd	.LC6.0(%rip), %xmm6
	movsd	%xmm6, -104(%rbp)		# r1

	movsd	%xmm2, %xmm8
	mulsd	.LC2.0(%rip), %xmm8
	movsd	%xmm3, %xmm9
	mulsd	.LC5.0(%rip), %xmm9
	movsd	%xmm4, %xmm5
	mulsd	.LCneg1(%rip), %xmm5
	addsd	%xmm9, %xmm8
	addsd	%xmm5, %xmm8
	divsd	.LC6.0(%rip), %xmm8
	movsd	%xmm8, -112(%rbp)		# r2

	# l0, l1, l2
	movsd	%xmm0, %xmm5
	mulsd	.LCneg1(%rip), %xmm5
	movsd	%xmm1, %xmm6
	mulsd	.LC5.0(%rip), %xmm6
	movsd	%xmm2, %xmm9
	mulsd	.LC2.0(%rip), %xmm9
	addsd	%xmm6, %xmm5
	addsd	%xmm9, %xmm5
	divsd	.LC6.0(%rip), %xmm5
	movsd	%xmm5, -120(%rbp)		# l0

	movsd	%xmm1, %xmm6
	mulsd	.LC2.0(%rip), %xmm6
	movsd	%xmm2, %xmm9
	mulsd	.LC5.0(%rip), %xmm9
	movsd	%xmm3, %xmm8
	mulsd	.LCneg1(%rip), %xmm8
	addsd	%xmm9, %xmm6
	addsd	%xmm8, %xmm6
	divsd	.LC6.0(%rip), %xmm6
	movsd	%xmm6, -128(%rbp)		# l1

	movsd	%xmm2, %xmm9
	mulsd	.LC11.0(%rip), %xmm9
	movsd	%xmm3, %xmm8
	mulsd	.LCneg7(%rip), %xmm8
	movsd	%xmm4, %xmm5
	mulsd	.LC2.0(%rip), %xmm5
	addsd	%xmm8, %xmm9
	addsd	%xmm5, %xmm9
	divsd	.LC6.0(%rip), %xmm9
	movsd	%xmm9, -136(%rbp)		# l2

	# Load c1, c2, c3
	movsd	-72(%rbp), %xmm7		# c1
	movsd	-80(%rbp), %xmm8		# c2
	movsd	-88(%rbp), %xmm9		# c3

	# Right weights: 0.1*c1, 0.6*c2, 0.3*c3
	movsd	.LC01(%rip), %xmm5
	mulsd	%xmm7, %xmm5		# w_r0 = 0.1*c1
	movsd	.LC06(%rip), %xmm6
	mulsd	%xmm8, %xmm6		# w_r1 = 0.6*c2
	movsd	.LC03(%rip), %xmm9
	mulsd	%xmm9, %xmm9		# w_r2 = 0.3*c3

	# Sum of right weights
	movsd	%xmm5, %xmm10
	addsd	%xmm6, %xmm10
	addsd	%xmm9, %xmm10		# xmm10 = sum_r

	# Right face = (w_r0*r0 + w_r1*r1 + w_r2*r2) / sum_r
	movsd	-96(%rbp), %xmm11		# r0
	mulsd	%xmm5, %xmm11		# w_r0*r0
	movsd	-104(%rbp), %xmm5		# r1
	mulsd	%xmm6, %xmm5		# w_r1*r1
	movsd	-112(%rbp), %xmm6		# r2
	mulsd	%xmm9, %xmm6		# w_r2*r2
	addsd	%xmm5, %xmm11
	addsd	%xmm6, %xmm11
	divsd	%xmm10, %xmm11		# xmm11 = right_face

	# Left weights: 0.3*c1, 0.6*c2, 0.1*c3
	movsd	.LC03(%rip), %xmm5
	mulsd	%xmm7, %xmm5		# w_l0 = 0.3*c1
	movsd	.LC06(%rip), %xmm6
	mulsd	%xmm8, %xmm6		# w_l1 = 0.6*c2
	movsd	.LC01(%rip), %xmm9
	mulsd	%xmm9, %xmm9		# w_l2 = 0.1*c3

	# Sum of left weights
	movsd	%xmm5, %xmm10
	addsd	%xmm6, %xmm10
	addsd	%xmm9, %xmm10		# xmm10 = sum_l

	# Left face = (w_l0*l0 + w_l1*l1 + w_l2*l2) / sum_l
	movsd	-120(%rbp), %xmm11		# l0
	mulsd	%xmm5, %xmm11		# w_l0*l0
	movsd	-128(%rbp), %xmm5		# l1
	mulsd	%xmm6, %xmm5		# w_l1*l1
	movsd	-136(%rbp), %xmm6		# l2
	mulsd	%xmm9, %xmm6		# w_l2*l2
	addsd	%xmm5, %xmm11
	addsd	%xmm6, %xmm11
	divsd	%xmm10, %xmm11		# xmm11 = left_face

	# Mix: face = flat[i]*face + (1-flat[i])*s2
	# s2 = xmm2, flat = xmm12
	movsd	%xmm12, %xmm5
	mulsd	%xmm11, %xmm5		# flat * face
	movsd	.LC1.0(%rip), %xmm6
	subsd	%xmm12, %xmm6		# 1-flat
	mulsd	%xmm2, %xmm6		# (1-flat)*s2
	addsd	%xmm5, %xmm6		# xmm6 = mixed_face

	# Store to qm and qp
	# qm offset: 7*i + v => (7*i+v)*8
	# qp offset: same
	movq	%rcx, %r8
	imulq	$7, %r8
	addq	%rdx, %r8		# r8 = 7*i + v
	sall	$3, %r8		# r8 = (7*i+v)*8

	movsd	%xmm6, (%r15, %r8, 1)		# qm
	movsd	%xmm6, (%rax, %r8, 1)		# qp

	# Increment v
	addq	$1, %rdx
	cmpq	$7, %rdx
	jl	.Lvarloop

	# Apply density and pressure floors
	# Density: qm[7*i] and qp[7*i], i.e., v=0
	# Pressure: qm[7*i+4] and qp[7*i+4], i.e., v=4
	# Compute offset for v=0: 7*i*8
	movq	%rcx, %r8
	imulq	$7, %r8
	sall	$3, %r8		# r8 = 7*i*8

	# Density left
	movsd	(%r15, %r8, 1), %xmm5
	comisd	%xmm10, %xmm5
	jbe	.Ldens_l_ok
	movsd	%xmm10, (%r15, %r8, 1)
.Ldens_l_ok:

	# Density right
	movsd	(%rax, %r8, 1), %xmm5
	comisd	%xmm10, %xmm5
	jbe	.Ldens_r_ok
	movsd	%xmm10, (%rax, %r8, 1)
.Ldens_r_ok:

	# Pressure left: offset + 32 (4*8)
	movsd	32(%r15, %r8, 1), %xmm5
	comisd	%xmm11, %xmm5
	jbe	.Lpres_l_ok
	movsd	%xmm11, 32(%r15, %r8, 1)
.Lpres_l_ok:

	# Pressure right
	movsd	32(%rax, %r8, 1), %xmm5
	comisd	%xmm11, %xmm5
	jbe	.Lpres_r_ok
	movsd	%xmm11, 32(%rax, %r8, 1)
.Lpres_r_ok:

	# Next cell
	addq	$1, %rcx

.Lloop_test:
	cmpq	%r12, %rcx
	jl	.Lloop_body

	# Done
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
