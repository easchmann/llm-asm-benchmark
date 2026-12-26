	.text
	.globl spark_weno
	.type spark_weno, @function

	.data
	.align 8
.Lconst_2_0:		.double 2.0
.Lconst_4_0:		.double 4.0
.Lconst_3_0:		.double 3.0
.Lconst_13_12:		.double 1.0833333333333333333
.Lconst_0_25:		.double 0.25
.Lconst_1e_36:		.double 1e-36
.Lconst_1_0:		.double 1.0
.Lconst_0_1:		.double 0.1
.Lconst_0_6:		.double 0.6
.Lconst_0_3:		.double 0.3
.Lconst_1_3:		.double 0.3333333333333333333
.Lconst_7_6:		.double 1.1666666666666666667
.Lconst_11_6:		.double 1.8333333333333333333
.Lconst_1_6:		.double 0.1666666666666666667
.Lconst_5_6:		.double 0.8333333333333333333
.Lconst_neg_1_6:	.double -0.1666666666666666667
.Lconst_2_6:		.double 0.3333333333333333333
.Lconst_0_0:		.double 0.0

	.text
spark_weno:
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	movq	%rsp, %rbp
	andq	$-32, %rsp

	# Save parameters
	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = q
	movq	%rdx, %r14		# r14 = flat
	movsd	%rcx, %xmm0		# xmm0 = smalldens
	movsd	%r8, %xmm1		# xmm1 = smallpres
	movq	%r9, %r15		# r15 = qm
	movq	(%rsp+8*9), %r11	# r11 = qp (8th arg, at offset 72 from new rsp)

	# Loop over i = 0 to n-1
	movq	$0, %rax
	jmp	.Lloop_check

.Lloop_body:
	movq	%rax, %r10		# r10 = i
	# Compute base offset for q: 7*i*8 = 56*i bytes
	# s0 = Q(i-2,v) = q[7*(i+2-2)+v] = q[7*i+v], byte offset = 56*i + 8*v
	# s1 = Q(i-1,v) = q[7*i+7+v],     byte offset = 56*i + 56 + 8*v
	# s2 = Q(i, v)   = q[7*i+14+v],    byte offset = 56*i + 112 + 8*v
	# s3 = Q(i+1,v)  = q[7*i+21+v],    byte offset = 56*i + 168 + 8*v
	# s4 = Q(i+2,v)  = q[7*i+28+v],    byte offset = 56*i + 224 + 8*v

	# Load flat[i]
	movsd	(%r14, %rax, 8), %xmm2	# xmm2 = f = flat[i]

	# Process all 7 variables
	movq	$0, %rcx		# rcx = v (0 to 6)

.Lvloop:
	# Load s0..s4
	movq	%r10, %rbx
	movq	%rbx, %r8
	imulq	$56, %r8		# r8 = 56*i
	movq	%rcx, %r9
	imulq	$8, %r9		# r9 = 8*v

	# s0 = q[7*i + v]
	lea	(%r13, %r8, 1, 8), %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm3	# s0

	# s1 = q[7*i + 7 + v]
	lea	(%r13, %r8, 1, 8), %r10
	addq	$56, %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm4	# s1

	# s2 = q[7*i + 14 + v]
	lea	(%r13, %r8, 1, 8), %r10
	addq	$112, %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm5	# s2

	# s3 = q[7*i + 21 + v]
	lea	(%r13, %r8, 1, 8), %r10
	addq	$168, %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm6	# s3

	# s4 = q[7*i + 28 + v]
	lea	(%r13, %r8, 1, 8), %r10
	addq	$224, %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm7	# s4

	# t1 = s0 - 2*s1 + s2
	movsd	%xmm3, %xmm8
	movsd	.Lconst_2_0(%rip), %xmm9
	mulsd	%xmm4, %xmm9		# 2*s1
	subsd	%xmm9, %xmm8		# s0 - 2*s1
	addsd	%xmm5, %xmm8		# t1 in xmm8

	# u1 = s0 - 4*s1 + 3*s2
	movsd	%xmm3, %xmm10
	movsd	.Lconst_4_0(%rip), %xmm11
	mulsd	%xmm4, %xmm11		# 4*s1
	subsd	%xmm11, %xmm10		# s0 - 4*s1
	movsd	.Lconst_3_0(%rip), %xmm11
	mulsd	%xmm5, %xmm11		# 3*s2
	addsd	%xmm11, %xmm10		# u1 in xmm10

	# b1 = (13/12)*t1*t1 + 0.25*u1*u1
	mulsd	%xmm8, %xmm8		# t1*t1
	movsd	%xmm10, %xmm13
	mulsd	%xmm13, %xmm13		# u1*u1
	movsd	.Lconst_0_25(%rip), %xmm14
	mulsd	%xmm13, %xmm14		# 0.25*u1*u1
	movsd	.Lconst_13_12(%rip), %xmm13
	mulsd	%xmm8, %xmm13		# (13/12)*t1*t1
	addsd	%xmm14, %xmm13		# b1 in xmm13

	# t2 = s1 - 2*s2 + s3
	movsd	%xmm4, %xmm8
	movsd	.Lconst_2_0(%rip), %xmm9
	mulsd	%xmm5, %xmm9
	subsd	%xmm9, %xmm8		# s1 - 2*s2
	addsd	%xmm6, %xmm8		# t2 in xmm8

	# u2 = s1 - s3
	movsd	%xmm4, %xmm10
	subsd	%xmm6, %xmm10		# u2 in xmm10

	# b2 = (13/12)*t2*t2 + 0.25*u2*u2
	mulsd	%xmm8, %xmm8
	movsd	%xmm10, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	.Lconst_0_25(%rip), %xmm15
	mulsd	%xmm14, %xmm15
	movsd	.Lconst_13_12(%rip), %xmm14
	mulsd	%xmm8, %xmm14
	addsd	%xmm15, %xmm14		# b2 in xmm14

	# t3 = s2 - 2*s3 + s4
	movsd	%xmm5, %xmm8
	movsd	.Lconst_2_0(%rip), %xmm9
	mulsd	%xmm6, %xmm9
	subsd	%xmm9, %xmm8		# s2 - 2*s3
	addsd	%xmm7, %xmm8		# t3 in xmm8

	# u3 = 3*s2 - 4*s3 + s4
	movsd	.Lconst_3_0(%rip), %xmm10
	mulsd	%xmm5, %xmm10		# 3*s2
	movsd	.Lconst_4_0(%rip), %xmm11
	mulsd	%xmm6, %xmm11		# 4*s3
	subsd	%xmm11, %xmm10		# 3*s2 - 4*s3
	addsd	%xmm7, %xmm10		# u3 in xmm10

	# b3 = (13/12)*t3*t3 + 0.25*u3*u3
	mulsd	%xmm8, %xmm8
	movsd	%xmm10, %xmm15
	mulsd	%xmm15, %xmm15
	movsd	.Lconst_0_25(%rip), %xmm11
	mulsd	%xmm15, %xmm11
	movsd	.Lconst_13_12(%rip), %xmm15
	mulsd	%xmm8, %xmm15
	addsd	%xmm11, %xmm15		# b3 in xmm15

	# tau = |b1 - b3|
	movsd	%xmm13, %xmm8		# b1
	subsd	%xmm15, %xmm8		# b1 - b3
	# fabs
	movsd	%xmm8, %xmm9
	movsd	.Lconst_0_0(%rip), %xmm10
	comisd	%xmm10, %xmm8
	jns	.Lno_tau_neg
	movaps	%xmm8, %xmm9
	pxor	%xmm9, %xmm9		# sign mask 0x80000000... wait, need proper sign bit
	# Use a constant sign mask
	movd	$0x80000000, %xmm9
	pxor	%xmm9, %xmm8
.Lno_tau_neg:
	# tau in xmm8

	# Save b1, b2, b3 for later use
	movsd	%xmm13, (%rsp)		# save b1
	movsd	%xmm14, 8(%rsp)	# save b2
	movsd	%xmm15, 16(%rsp)	# save b3

	# b1_new = 1.0 + tau / (b1 + 1e-36)
	movsd	(%rsp), %xmm9
	movsd	.Lconst_1e_36(%rip), %xmm10
	addsd	%xmm10, %xmm9		# b1 + 1e-36
	movsd	%xmm8, %xmm10
	divsd	%xmm9, %xmm10		# tau / (b1 + 1e-36)
	movsd	.Lconst_1_0(%rip), %xmm9
	addsd	%xmm10, %xmm9		# b1_new in xmm9

	# b2_new = 1.0 + tau / (b2 + 1e-36)
	movsd	8(%rsp), %xmm10
	movsd	.Lconst_1e_36(%rip), %xmm11
	addsd	%xmm11, %xmm10		# b2 + 1e-36
	movsd	%xmm8, %xmm11
	divsd	%xmm10, %xmm11
	movsd	.Lconst_1_0(%rip), %xmm10
	addsd	%xmm11, %xmm10		# b2_new in xmm10

	# b3_new = 1.0 + tau / (b3 + 1e-36)
	movsd	16(%rsp), %xmm11
	movsd	.Lconst_1e_36(%rip), %xmm13
	addsd	%xmm13, %xmm11		# b3 + 1e-36
	movsd	%xmm8, %xmm13
	divsd	%xmm11, %xmm13
	movsd	.Lconst_1_0(%rip), %xmm11
	addsd	%xmm13, %xmm11		# b3_new in xmm11

	# Save b1_new, b2_new, b3_new
	movsd	%xmm9, 24(%rsp)	# save b1_new
	movsd	%xmm10, 32(%rsp)	# save b2_new
	movsd	%xmm11, 40(%rsp)	# save b3_new

	# a1 = 0.1 * b1_new, a2 = 0.6 * b2_new, a3 = 0.3 * b3_new
	movsd	.Lconst_0_1(%rip), %xmm8
	mulsd	%xmm9, %xmm8		# a1
	movsd	.Lconst_0_6(%rip), %xmm12
	mulsd	%xmm10, %xmm12		# a2
	movsd	.Lconst_0_3(%rip), %xmm13
	mulsd	%xmm11, %xmm13		# a3

	# inv = 1.0 / (a1 + a2 + a3)
	movsd	%xmm8, %xmm14
	addsd	%xmm12, %xmm14
	addsd	%xmm13, %xmm14		# a1+a2+a3
	movsd	.Lconst_1_0(%rip), %xmm15
	divsd	%xmm14, %xmm15		# inv in xmm15

	# Compute up:
	# up = inv * [a1*(2/6*s0 - 7/6*s1 + 11/6*s2) + a2*(-1/6*s1 + 5/6*s2 + 2/6*s3) + a3*(2/6*s2 + 5/6*s3 - 1/6*s4)]

	# p1 = 2/6*s0 - 7/6*s1 + 11/6*s2
	movsd	.Lconst_1_3(%rip), %xmm14
	mulsd	%xmm3, %xmm14		# (2/6)*s0
	movsd	.Lconst_7_6(%rip), %xmm10
	mulsd	%xmm4, %xmm10		# (7/6)*s1
	subsd	%xmm10, %xmm14		# (2/6)*s0 - (7/6)*s1
	movsd	.Lconst_11_6(%rip), %xmm10
	mulsd	%xmm5, %xmm10		# (11/6)*s2
	addsd	%xmm10, %xmm14		# p1

	# p2 = -1/6*s1 + 5/6*s2 + 2/6*s3
	movsd	.Lconst_neg_1_6(%rip), %xmm10
	mulsd	%xmm4, %xmm10		# (-1/6)*s1
	movsd	.Lconst_5_6(%rip), %xmm13
	mulsd	%xmm5, %xmm13		# (5/6)*s2
	addsd	%xmm10, %xmm13		# (-1/6)*s1 + (5/6)*s2
	movsd	.Lconst_2_6(%rip), %xmm10
	mulsd	%xmm6, %xmm10		# (2/6)*s3
	addsd	%xmm10, %xmm13		# p2

	# p3 = 2/6*s2 + 5/6*s3 - 1/6*s4
	movsd	.Lconst_2_6(%rip), %xmm10
	mulsd	%xmm5, %xmm10		# (2/6)*s2
	movsd	.Lconst_5_6(%rip), %xmm11
	mulsd	%xmm6, %xmm11		# (5/6)*s3
	addsd	%xmm11, %xmm10		# (2/6)*s2 + (5/6)*s3
	movsd	.Lconst_neg_1_6(%rip), %xmm11
	mulsd	%xmm7, %xmm11		# (-1/6)*s4
	addsd	%xmm11, %xmm10		# p3

	# up_inner = a1*p1 + a2*p2 + a3*p3
	movsd	%xmm14, %xmm11
	mulsd	%xmm8, %xmm11		# a1*p1
	movsd	%xmm13, %xmm10
	mulsd	%xmm12, %xmm10		# a2*p2
	addsd	%xmm10, %xmm11		# a1*p1 + a2*p2
	movsd	%xmm10, %xmm10		# p3 is in xmm10
	mulsd	%xmm13, %xmm10		# a3*p3
	addsd	%xmm10, %xmm11		# up_inner

	# up = inv * up_inner
	mulsd	%xmm15, %xmm11		# up before blending

	# up = f * up + (1-f) * s2
	movsd	%xmm2, %xmm14
	mulsd	%xmm11, %xmm14		# f * up
	movsd	.Lconst_1_0(%rip), %xmm10
	subsd	%xmm2, %xmm10		# 1-f
	mulsd	%xmm5, %xmm10		# (1-f)*s2
	addsd	%xmm10, %xmm14		# up in xmm14

	# Now compute um
	# a1 = 0.3 * b1_new, a2 = 0.6 * b2_new, a3 = 0.1 * b3_new
	movsd	24(%rsp), %xmm9
	movsd	32(%rsp), %xmm10
	movsd	40(%rsp), %xmm11

	movsd	.Lconst_0_3(%rip), %xmm8
	mulsd	%xmm9, %xmm8		# a1
	movsd	.Lconst_0_6(%rip), %xmm12
	mulsd	%xmm10, %xmm12		# a2
	movsd	.Lconst_0_1(%rip), %xmm13
	mulsd	%xmm11, %xmm13		# a3

	# inv = 1.0 / (a1 + a2 + a3)
	movsd	%xmm8, %xmm14
	addsd	%xmm12, %xmm14
	addsd	%xmm13, %xmm14
	movsd	.Lconst_1_0(%rip), %xmm15
	divsd	%xmm14, %xmm15		# inv in xmm15

	# Compute um:
	# um = inv * [a1*(-1/6*s0 + 5/6*s1 + 2/6*s2) + a2*(2/6*s1 + 5/6*s2 - 1/6*s3) + a3*(11/6*s2 - 7/6*s3 + 2/6*s4)]

	# p1 = -1/6*s0 + 5/6*s1 + 2/6*s2
	movsd	.Lconst_neg_1_6(%rip), %xmm14
	mulsd	%xmm3, %xmm14		# (-1/6)*s0
	movsd	.Lconst_5_6(%rip), %xmm10
	mulsd	%xmm4, %xmm10		# (5/6)*s1
	addsd	%xmm10, %xmm14		# (-1/6)*s0 + (5/6)*s1
	movsd	.Lconst_2_6(%rip), %xmm10
	mulsd	%xmm5, %xmm10		# (2/6)*s2
	addsd	%xmm10, %xmm14		# p1

	# p2 = 2/6*s1 + 5/6*s2 - 1/6*s3
	movsd	.Lconst_2_6(%rip), %xmm10
	mulsd	%xmm4, %xmm10		# (2/6)*s1
	movsd	.Lconst_5_6(%rip), %xmm13
	mulsd	%xmm5, %xmm13		# (5/6)*s2
	addsd	%xmm10, %xmm13		# (2/6)*s1 + (5/6)*s2
	movsd	.Lconst_neg_1_6(%rip), %xmm10
	mulsd	%xmm6, %xmm10		# (-1/6)*s3
	addsd	%xmm10, %xmm13		# p2

	# p3 = 11/6*s2 - 7/6*s3 + 2/6*s4
	movsd	.Lconst_11_6(%rip), %xmm10
	mulsd	%xmm5, %xmm10		# (11/6)*s2
	movsd	.Lconst_7_6(%rip), %xmm11
	mulsd	%xmm6, %xmm11		# (7/6)*s3
	subsd	%xmm11, %xmm10		# (11/6)*s2 - (7/6)*s3
	movsd	.Lconst_2_6(%rip), %xmm11
	mulsd	%xmm7, %xmm11		# (2/6)*s4
	addsd	%xmm11, %xmm10		# p3

	# um_inner = a1*p1 + a2*p2 + a3*p3
	movsd	%xmm14, %xmm11
	mulsd	%xmm8, %xmm11		# a1*p1
	movsd	%xmm13, %xmm10
	mulsd	%xmm12, %xmm10		# a2*p2
	addsd	%xmm10, %xmm11		# a1*p1 + a2*p2
	mulsd	%xmm13, %xmm10		# a3*p3
	addsd	%xmm10, %xmm11		# um_inner

	# um = inv * um_inner
	mulsd	%xmm15, %xmm11		# um before blending

	# um = f * um + (1-f) * s2
	movsd	%xmm2, %xmm14
	mulsd	%xmm11, %xmm14		# f * um
	movsd	.Lconst_1_0(%rip), %xmm10
	subsd	%xmm2, %xmm10		# 1-f
	mulsd	%xmm5, %xmm10		# (1-f)*s2
	addsd	%xmm10, %xmm14		# um in xmm14

	# Check if (up - s2) * (s2 - um) <= 0
	# up in xmm14, um in xmm14 (overwritten), s2 in xmm5
	# We need up. Let me reload it. Actually, up was in xmm14 earlier but now xmm14 has um.
	# Let me store um first, then recompute up or just use the fact that we can check after.
	# Actually, let me just save um, recompute up, then do the check.
	# For simplicity, let me store um to qm, then recompute up for the check.

	# Store um to qm[7*i + v]
	movq	%r10, %rbx
	movq	%rbx, %r8
	imulq	$56, %r8		# r8 = 56*i
	movq	%rcx, %r9
	imulq	$8, %r9		# r9 = 8*v
	addq	%r9, %r8
	movsd	%xmm14, (%r15, %r8)	# qm[7*i+v] = um

	# Now recompute up for the check
	# up = f * up_inner + (1-f) * s2
	# We need up_inner again. Let me just recompute it.
	# Load b1_new, b2_new, b3_new
	movsd	24(%rsp), %xmm9
	movsd	32(%rsp), %xmm10
	movsd	40(%rsp), %xmm11

	movsd	.Lconst_0_1(%rip), %xmm8
	mulsd	%xmm9, %xmm8		# a1
	movsd	.Lconst_0_6(%rip), %xmm12
	mulsd	%xmm10, %xmm12		# a2
	movsd	.Lconst_0_3(%rip), %xmm13
	mulsd	%xmm11, %xmm13		# a3

	movsd	%xmm8, %xmm14
	addsd	%xmm12, %xmm14
	addsd	%xmm13, %xmm14
	movsd	.Lconst_1_0(%rip), %xmm15
	divsd	%xmm14, %xmm15		# inv

	# p1 = 2/6*s0 - 7/6*s1 + 11/6*s2
	movsd	.Lconst_1_3(%rip), %xmm14
	mulsd	%xmm3, %xmm14
	movsd	.Lconst_7_6(%rip), %xmm10
	mulsd	%xmm4, %xmm10
	subsd	%xmm10, %xmm14
	movsd	.Lconst_11_6(%rip), %xmm10
	mulsd	%xmm5, %xmm10
	addsd	%xmm10, %xmm14

	# p2 = -1/6*s1 + 5/6*s2 + 2/6*s3
	movsd	.Lconst_neg_1_6(%rip), %xmm10
	mulsd	%xmm4, %xmm10
	movsd	.Lconst_5_6(%rip), %xmm13
	mulsd	%xmm5, %xmm13
	addsd	%xmm10, %xmm13
	movsd	.Lconst_2_6(%rip), %xmm10
	mulsd	%xmm6, %xmm10
	addsd	%xmm10, %xmm13

	# p3 = 2/6*s2 + 5/6*s3 - 1/6*s4
	movsd	.Lconst_2_6(%rip), %xmm10
	mulsd	%xmm5, %xmm10
	movsd	.Lconst_5_6(%rip), %xmm11
	mulsd	%xmm6, %xmm11
	addsd	%xmm11, %xmm10
	movsd	.Lconst_neg_1_6(%rip), %xmm11
	mulsd	%xmm7, %xmm11
	addsd	%xmm11, %xmm10

	# up_inner = a1*p1 + a2*p2 + a3*p3
	movsd	%xmm14, %xmm11
	mulsd	%xmm8, %xmm11		# a1*p1
	movsd	%xmm13, %xmm10
	mulsd	%xmm12, %xmm10		# a2*p2
	addsd	%xmm10, %xmm11
	mulsd	%xmm13, %xmm10		# a3*p3
	addsd	%xmm10, %xmm11		# up_inner

	# up = inv * up_inner
	mulsd	%xmm15, %xmm11

	# up = f * up + (1-f) * s2
	movsd	%xmm2, %xmm14
	mulsd	%xmm11, %xmm14		# f * up
	movsd	.Lconst_1_0(%rip), %xmm10
	subsd	%xmm2, %xmm10		# 1-f
	mulsd	%xmm5, %xmm10		# (1-f)*s2
	addsd	%xmm10, %xmm14		# up in xmm14

	# Store up to qp[7*i + v]
	addq	%r9, %r8		# r8 = 56*i + 8*v (already computed above, but let me re-verify)
	movsd	%xmm14, (%r11, %r8)	# qp[7*i+v] = up

	# Check if (up - s2) * (s2 - um) <= 0
	# up in xmm14, s2 in xmm5, um was stored, need to reload or use saved value
	# Let me reload um from qm
	movsd	(%r15, %r8), %xmm10	# um
	movsd	%xmm14, %xmm8
	subsd	%xmm5, %xmm8		# up - s2
	movsd	%xmm5, %xmm9
	subsd	%xmm10, %xmm9		# s2 - um
	mulsd	%xmm9, %xmm8		# (up-s2)*(s2-um)
	comisd	.Lconst_0_0(%rip), %xmm8
	jg	.Lskip_clamp
	# (up-s2)*(s2-um) <= 0, so set both to s2
	movsd	%xmm5, %xmm14		# up = s2
	movsd	%xmm5, (%r15, %r8)	# qm[7*i+v] = s2
	movsd	%xmm14, (%r11, %r8)	# qp[7*i+v] = s2
.Lskip_clamp:

	# Increment v
	addq	$1, %rcx
	cmpq	$7, %rcx
	jl	.Lvloop

	# After v loop, do density/pressure clamping
	movq	%r10, %rbx
	movq	%rbx, %r8
	imulq	$56, %r8		# r8 = 56*i

	# qp[7*i+0] (DENS)
	movsd	(%r11, %r8), %xmm8
	comisd	%xmm0, %xmm8
	jnl	.Lno_dens_p
	movsd	%xmm0, (%r11, %r8)
.Lno_dens_p:
	# qp[7*i+4] (PRES)
	addq	$32, %r8		# offset for index 4
	movsd	(%r11, %r8), %xmm8
	comisd	%xmm1, %xmm8
	jnl	.Lno_pres_p
	movsd	%xmm1, (%r11, %r8)
.Lno_pres_p:
	# qm[7*i+0] (DENS)
	subq	$32, %r8		# back to offset 0
	movsd	(%r15, %r8), %xmm8
	comisd	%xmm0, %xmm8
	jnl	.Lno_dens_m
	movsd	%xmm0, (%r15, %r8)
.Lno_dens_m:
	# qm[7*i+4] (PRES)
	addq	$32, %r8		# offset for index 4
	movsd	(%r15, %r8), %xmm8
	comisd	%xmm1, %xmm8
	jnl	.Lno_pres_m
	movsd	%xmm1, (%r15, %r8)
.Lno_pres_m:

	# Increment i
	addq	$1, %rax

.Lloop_check:
	cmpq	%r12, %rax
	jl	.Lloop_body

	# Restore and return
	leave
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size spark_weno, .-spark_weno
