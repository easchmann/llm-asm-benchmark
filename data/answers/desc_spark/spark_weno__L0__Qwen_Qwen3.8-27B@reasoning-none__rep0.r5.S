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
.Lconst_2_6:		.double 0.3333333333333333333
.Lconst_7_6:		.double 1.1666666666666666667
.Lconst_11_6:		.double 1.8333333333333333333
.Lconst_1_6:		.double 0.1666666666666666667
.Lconst_5_6:		.double 0.8333333333333333333
.Lconst_neg_1_6:	.double -0.1666666666666666667
.Lconst_0_0:		.double 0.0

	.text
spark_weno:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	andq	$-32, %rsp
	subq	$160, %rsp

	# Parameters:
	# rdi=n, rsi=q, rdx=flat, rcx=smalldens, r8=smallpres, r9=qm, [orig_rsp+8]=qp
	# Save qp before we lose track of it.
	# After pushq %rbp and 7 more pushes, rbp points to saved old rbp.
	# The original rsp (before pushq %rbp) had qp at +8.
	# rbp = original_rsp - 8 (since pushq %rbp decremented rsp by 8, then we set rbp to that).
	# Wait: pushq %rbp -> rsp -= 8, [rsp] = old_rbp. Then movq %rsp, %rbp.
	# So rbp = original_rsp - 8.
	# Then we pushed 7 more registers: rsp = rbp - 56.
	# Original stack args: qp was at original_rsp + 8 = (rbp + 8) + 8 = rbp + 16? 
	# No. Let me think again.
	# Entry: rsp points to first stack arg. 7th arg (qm) was in r9, 8th arg (qp) at [rsp].
	# After pushq %rbp: rsp = entry_rsp - 8. [rsp] = old_rbp. rbp = entry_rsp - 8.
	# So entry_rsp = rbp + 8. qp was at entry_rsp = rbp + 8.
	movq	8(%rbp), %r11	# r11 = qp

	movq	%rdi, %r12		# r12 = n
	movq	%rsi, %r13		# r13 = q
	movq	%rdx, %r14		# r14 = flat
	movq	%rcx, %xmm0		# xmm0 = smalldens
	movq	%r8, %xmm1		# xmm1 = smallpres
	movq	%r9, %r15		# r15 = qm

	# Loop over i = 0 to n-1
	movq	$0, %rax
	cmpq	%r12, %rax
	jge	.Lend_func

.Lloop_body:
	movq	%rax, %r10		# r10 = i
	# Compute base offset for q: 7*i*8 = 56*i bytes
	movq	%r10, %r8
	imulq	$56, %r8		# r8 = 56*i

	# Load flat[i]
	movsd	(%r14, %rax, 8), %xmm2	# xmm2 = f = flat[i]

	# Process all 7 variables
	movq	$0, %rcx		# rcx = v (0 to 6)

.Lvloop:
	movq	%rcx, %r9
	imulq	$8, %r9		# r9 = 8*v

	# s0 = q[7*(i-2)+v] = q[7*i - 14 + v], byte offset = 56*i - 112 + 8*v
	lea	(%r13, %r8, 1), %r10
	subq	$112, %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm3	# s0

	# s1 = q[7*(i-1)+v] = q[7*i - 7 + v], byte offset = 56*i - 56 + 8*v
	lea	(%r13, %r8, 1), %r10
	subq	$56, %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm4	# s1

	# s2 = q[7*i+v], byte offset = 56*i + 8*v
	lea	(%r13, %r8, 1), %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm5	# s2

	# s3 = q[7*(i+1)+v] = q[7*i + 7 + v], byte offset = 56*i + 56 + 8*v
	lea	(%r13, %r8, 1), %r10
	addq	$56, %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm6	# s3

	# s4 = q[7*(i+2)+v] = q[7*i + 14 + v], byte offset = 56*i + 112 + 8*v
	lea	(%r13, %r8, 1), %r10
	addq	$112, %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm7	# s4

	# t1 = s0 - 2*s1 + s2
	movsd	%xmm3, %xmm8
	movsd	%xmm4, %xmm9
	mulsd	.Lconst_2_0(%rip), %xmm9	# 2*s1
	subsd	%xmm9, %xmm8		# s0 - 2*s1
	addsd	%xmm5, %xmm8		# t1 in xmm8

	# u1 = s0 - 4*s1 + 3*s2
	movsd	%xmm3, %xmm10
	movsd	%xmm4, %xmm11
	mulsd	.Lconst_4_0(%rip), %xmm11	# 4*s1
	subsd	%xmm11, %xmm10		# s0 - 4*s1
	movsd	%xmm5, %xmm11
	mulsd	.Lconst_3_0(%rip), %xmm11	# 3*s2
	addsd	%xmm11, %xmm10		# u1 in xmm10

	# b1 = (13/12)*t1*t1 + 0.25*u1*u1
	mulsd	%xmm8, %xmm8		# t1*t1
	movsd	%xmm10, %xmm13
	mulsd	%xmm13, %xmm13		# u1*u1
	movsd	%xmm13, %xmm14
	mulsd	.Lconst_0_25(%rip), %xmm14	# 0.25*u1*u1
	mulsd	.Lconst_13_12(%rip), %xmm8	# (13/12)*t1*t1
	addsd	%xmm14, %xmm8		# b1 in xmm8

	# t2 = s1 - 2*s2 + s3
	movsd	%xmm4, %xmm10
	movsd	%xmm5, %xmm11
	mulsd	.Lconst_2_0(%rip), %xmm11	# 2*s2
	subsd	%xmm11, %xmm10		# s1 - 2*s2
	addsd	%xmm6, %xmm10		# t2 in xmm10

	# u2 = s1 - s3
	movsd	%xmm4, %xmm13
	subsd	%xmm6, %xmm13		# u2 in xmm13

	# b2 = (13/12)*t2*t2 + 0.25*u2*u2
	mulsd	%xmm10, %xmm10		# t2*t2
	movsd	%xmm13, %xmm14
	mulsd	%xmm14, %xmm14		# u2*u2
	movsd	%xmm14, %xmm15
	mulsd	.Lconst_0_25(%rip), %xmm15	# 0.25*u2*u2
	mulsd	.Lconst_13_12(%rip), %xmm10	# (13/12)*t2*t2
	addsd	%xmm15, %xmm10		# b2 in xmm10

	# t3 = s2 - 2*s3 + s4
	movsd	%xmm5, %xmm11
	movsd	%xmm6, %xmm13
	mulsd	.Lconst_2_0(%rip), %xmm13	# 2*s3
	subsd	%xmm13, %xmm11		# s2 - 2*s3
	addsd	%xmm7, %xmm11		# t3 in xmm11

	# u3 = 3*s2 - 4*s3 + s4
	movsd	%xmm5, %xmm14
	mulsd	.Lconst_3_0(%rip), %xmm14	# 3*s2
	movsd	%xmm6, %xmm15
	mulsd	.Lconst_4_0(%rip), %xmm15	# 4*s3
	subsd	%xmm15, %xmm14		# 3*s2 - 4*s3
	addsd	%xmm7, %xmm14		# u3 in xmm14

	# b3 = (13/12)*t3*t3 + 0.25*u3*u3
	mulsd	%xmm11, %xmm11		# t3*t3
	movsd	%xmm14, %xmm15
	mulsd	%xmm15, %xmm15		# u3*u3
	movsd	%xmm15, %xmm13
	mulsd	.Lconst_0_25(%rip), %xmm13	# 0.25*u3*u3
	mulsd	.Lconst_13_12(%rip), %xmm11	# (13/12)*t3*t3
	addsd	%xmm13, %xmm11		# b3 in xmm11

	# tau = |b1 - b3|
	movsd	%xmm8, %xmm14
	subsd	%xmm11, %xmm14		# b1 - b3
	# fabs: clear sign bit
	movdqa	%xmm14, %xmm15
	movq	$0x8000000000000000, %rax
	movq	%rax, %xmm15
	pxor	%xmm15, %xmm14		# tau in xmm14

	# Save b1, b2, b3 to stack
	movsd	%xmm8, 0(%rsp)		# b1
	movsd	%xmm10, 8(%rsp)		# b2
	movsd	%xmm11, 16(%rsp)	# b3

	# b1_new = 1.0 + tau / (b1 + 1e-36)
	movsd	0(%rsp), %xmm8
	movsd	%xmm8, %xmm10
	addsd	.Lconst_1e_36(%rip), %xmm10	# b1 + 1e-36
	movsd	%xmm14, %xmm11
	divsd	%xmm10, %xmm11		# tau / (b1 + 1e-36)
	addsd	.Lconst_1_0(%rip), %xmm11		# b1_new in xmm11

	# b2_new = 1.0 + tau / (b2 + 1e-36)
	movsd	8(%rsp), %xmm8
	movsd	%xmm8, %xmm10
	addsd	.Lconst_1e_36(%rip), %xmm10	# b2 + 1e-36
	movsd	%xmm14, %xmm12
	divsd	%xmm10, %xmm12		# tau / (b2 + 1e-36)
	addsd	.Lconst_1_0(%rip), %xmm12		# b2_new in xmm12

	# b3_new = 1.0 + tau / (b3 + 1e-36)
	movsd	16(%rsp), %xmm8
	movsd	%xmm8, %xmm10
	addsd	.Lconst_1e_36(%rip), %xmm10	# b3 + 1e-36
	movsd	%xmm14, %xmm13
	divsd	%xmm10, %xmm13		# tau / (b3 + 1e-36)
	addsd	.Lconst_1_0(%rip), %xmm13		# b3_new in xmm13

	# Save b1_new, b2_new, b3_new
	movsd	%xmm11, 24(%rsp)	# b1_new
	movsd	%xmm12, 32(%rsp)	# b2_new
	movsd	%xmm13, 40(%rsp)	# b3_new

	# a1 = 0.1 * b1_new, a2 = 0.6 * b2_new, a3 = 0.3 * b3_new
	movsd	%xmm11, %xmm8
	mulsd	.Lconst_0_1(%rip), %xmm8		# a1 in xmm8
	movsd	%xmm12, %xmm10
	mulsd	.Lconst_0_6(%rip), %xmm10		# a2 in xmm10
	movsd	%xmm13, %xmm11
	mulsd	.Lconst_0_3(%rip), %xmm11		# a3 in xmm11

	# inv = 1.0 / (a1 + a2 + a3)
	movsd	%xmm8, %xmm12
	addsd	%xmm10, %xmm12
	addsd	%xmm11, %xmm12		# a1+a2+a3
	movsd	.Lconst_1_0(%rip), %xmm13
	divsd	%xmm12, %xmm13		# inv in xmm13

	# Save a1, a2, a3, inv
	movsd	%xmm8, 48(%rsp)		# a1
	movsd	%xmm10, 56(%rsp)		# a2
	movsd	%xmm11, 64(%rsp)		# a3
	movsd	%xmm13, 72(%rsp)		# inv

	# Compute up:
	# up = inv * [a1*(2/6*s0 - 7/6*s1 + 11/6*s2) + a2*(-1/6*s1 + 5/6*s2 + 2/6*s3) + a3*(2/6*s2 + 5/6*s3 - 1/6*s4)]

	# p1 = 2/6*s0 - 7/6*s1 + 11/6*s2
	movsd	%xmm3, %xmm14
	mulsd	.Lconst_2_6(%rip), %xmm14		# (2/6)*s0
	movsd	%xmm4, %xmm15
	mulsd	.Lconst_7_6(%rip), %xmm15		# (7/6)*s1
	subsd	%xmm15, %xmm14		# (2/6)*s0 - (7/6)*s1
	movsd	%xmm5, %xmm15
	mulsd	.Lconst_11_6(%rip), %xmm15		# (11/6)*s2
	addsd	%xmm15, %xmm14		# p1 in xmm14
	movsd	%xmm14, 80(%rsp)		# save p1

	# p2 = -1/6*s1 + 5/6*s2 + 2/6*s3
	movsd	%xmm4, %xmm15
	mulsd	.Lconst_neg_1_6(%rip), %xmm15	# (-1/6)*s1
	movsd	%xmm5, %xmm12
	mulsd	.Lconst_5_6(%rip), %xmm12		# (5/6)*s2
	addsd	%xmm15, %xmm12		# (-1/6)*s1 + (5/6)*s2
	movsd	%xmm6, %xmm15
	mulsd	.Lconst_2_6(%rip), %xmm15		# (2/6)*s3
	addsd	%xmm15, %xmm12		# p2 in xmm12
	movsd	%xmm12, 88(%rsp)		# save p2

	# p3 = 2/6*s2 + 5/6*s3 - 1/6*s4
	movsd	%xmm5, %xmm15
	mulsd	.Lconst_2_6(%rip), %xmm15		# (2/6)*s2
	movsd	%xmm6, %xmm10
	mulsd	.Lconst_5_6(%rip), %xmm10		# (5/6)*s3
	addsd	%xmm10, %xmm15		# (2/6)*s2 + (5/6)*s3
	movsd	%xmm7, %xmm10
	mulsd	.Lconst_neg_1_6(%rip), %xmm10	# (-1/6)*s4
	addsd	%xmm10, %xmm15		# p3 in xmm15
	movsd	%xmm15, 96(%rsp)		# save p3

	# up_inner = a1*p1 + a2*p2 + a3*p3
	movsd	48(%rsp), %xmm8
	movsd	80(%rsp), %xmm10
	mulsd	%xmm8, %xmm10		# a1*p1
	movsd	56(%rsp), %xmm11
	movsd	88(%rsp), %xmm12
	mulsd	%xmm11, %xmm12		# a2*p2
	addsd	%xmm12, %xmm10		# a1*p1 + a2*p2
	movsd	64(%rsp), %xmm11
	movsd	96(%rsp), %xmm12
	mulsd	%xmm11, %xmm12		# a3*p3
	addsd	%xmm12, %xmm10		# up_inner in xmm10

	# up = inv * up_inner
	movsd	72(%rsp), %xmm13
	mulsd	%xmm13, %xmm10		# up before blending

	# up = f * up + (1-f) * s2
	movsd	%xmm2, %xmm14
	mulsd	%xmm10, %xmm14		# f * up
	movsd	.Lconst_1_0(%rip), %xmm11
	subsd	%xmm2, %xmm11		# 1-f
	mulsd	%xmm5, %xmm11		# (1-f)*s2
	addsd	%xmm11, %xmm14		# up in xmm14
	movsd	%xmm14, 104(%rsp)		# save up

	# Now compute um
	# a1 = 0.3 * b1_new, a2 = 0.6 * b2_new, a3 = 0.1 * b3_new
	movsd	24(%rsp), %xmm8
	mulsd	.Lconst_0_3(%rip), %xmm8		# a1 in xmm8
	movsd	32(%rsp), %xmm10
	mulsd	.Lconst_0_6(%rip), %xmm10		# a2 in xmm10
	movsd	40(%rsp), %xmm11
	mulsd	.Lconst_0_1(%rip), %xmm11		# a3 in xmm11

	# inv = 1.0 / (a1 + a2 + a3)
	movsd	%xmm8, %xmm12
	addsd	%xmm10, %xmm12
	addsd	%xmm11, %xmm12		# a1+a2+a3
	movsd	.Lconst_1_0(%rip), %xmm13
	divsd	%xmm12, %xmm13		# inv in xmm13

	# Save a1, a2, a3, inv for um
	movsd	%xmm8, 112(%rsp)		# a1_um
	movsd	%xmm10, 120(%rsp)		# a2_um
	movsd	%xmm11, 128(%rsp)		# a3_um
	movsd	%xmm13, 136(%rsp)		# inv_um

	# Compute um:
	# um = inv * [a1*(-1/6*s0 + 5/6*s1 + 2/6*s2) + a2*(2/6*s1 + 5/6*s2 - 1/6*s3) + a3*(11/6*s2 - 7/6*s3 + 2/6*s4)]

	# p1 = -1/6*s0 + 5/6*s1 + 2/6*s2
	movsd	%xmm3, %xmm14
	mulsd	.Lconst_neg_1_6(%rip), %xmm14	# (-1/6)*s0
	movsd	%xmm4, %xmm15
	mulsd	.Lconst_5_6(%rip), %xmm15		# (5/6)*s1
	addsd	%xmm15, %xmm14		# (-1/6)*s0 + (5/6)*s1
	movsd	%xmm5, %xmm15
	mulsd	.Lconst_2_6(%rip), %xmm15		# (2/6)*s2
	addsd	%xmm15, %xmm14		# p1 in xmm14
	movsd	%xmm14, 144(%rsp)		# save p1_um

	# p2 = 2/6*s1 + 5/6*s2 - 1/6*s3
	movsd	%xmm4, %xmm15
	mulsd	.Lconst_2_6(%rip), %xmm15		# (2/6)*s1
	movsd	%xmm5, %xmm12
	mulsd	.Lconst_5_6(%rip), %xmm12		# (5/6)*s2
	addsd	%xmm12, %xmm15		# (2/6)*s1 + (5/6)*s2
	movsd	%xmm6, %xmm12
	mulsd	.Lconst_neg_1_6(%rip), %xmm12	# (-1/6)*s3
	addsd	%xmm12, %xmm15		# p2 in xmm15
	movsd	%xmm15, 152(%rsp)		# save p2_um

	# p3 = 11/6*s2 - 7/6*s3 + 2/6*s4
	movsd	%xmm5, %xmm12
	mulsd	.Lconst_11_6(%rip), %xmm12		# (11/6)*s2
	movsd	%xmm6, %xmm11
	mulsd	.Lconst_7_6(%rip), %xmm11		# (7/6)*s3
	subsd	%xmm11, %xmm12		# (11/6)*s2 - (7/6)*s3
	movsd	%xmm7, %xmm11
	mulsd	.Lconst_2_6(%rip), %xmm11		# (2/6)*s4
	addsd	%xmm11, %xmm12		# p3 in xmm12
	movsd	%xmm12, 160(%rsp)		# save p3_um

	# um_inner = a1*p1 + a2*p2 + a3*p3
	movsd	112(%rsp), %xmm8
	movsd	144(%rsp), %xmm10
	mulsd	%xmm8, %xmm10		# a1*p1
	movsd	120(%rsp), %xmm11
	movsd	152(%rsp), %xmm12
	mulsd	%xmm11, %xmm12		# a2*p2
	addsd	%xmm12, %xmm10		# a1*p1 + a2*p2
	movsd	128(%rsp), %xmm11
	movsd	160(%rsp), %xmm12
	mulsd	%xmm11, %xmm12		# a3*p3
	addsd	%xmm12, %xmm10		# um_inner in xmm10

	# um = inv * um_inner
	movsd	136(%rsp), %xmm13
	mulsd	%xmm13, %xmm10		# um before blending

	# um = f * um + (1-f) * s2
	movsd	%xmm2, %xmm14
	mulsd	%xmm10, %xmm14		# f * um
	movsd	.Lconst_1_0(%rip), %xmm11
	subsd	%xmm2, %xmm11		# 1-f
	mulsd	%xmm5, %xmm11		# (1-f)*s2
	addsd	%xmm11, %xmm14		# um in xmm14
	movsd	%xmm14, 168(%rsp)		# save um

	# Load up and um
	movsd	104(%rsp), %xmm10		# up in xmm10
	movsd	168(%rsp), %xmm14		# um in xmm14

	# Compute output index: 7*i + v, byte offset = 56*i + 8*v
	movq	%r8, %r9		# r9 = 56*i (from earlier, but r9 was used for 8*v, let me recompute)
	# r8 = 56*i, and we need 8*v which was in... let me use rcx
	movq	%rcx, %r9
	imulq	$8, %r9		# r9 = 8*v
	lea	(%r15, %r8, 1), %r10	# r10 = qm + 56*i
	addq	%r9, %r10		# r10 = qm + 56*i + 8*v
	lea	(%r11, %r8, 1), %r12	# r12 = qp + 56*i
	addq	%r9, %r12		# r12 = qp + 56*i + 8*v

	# Check if (up - s2) * (s2 - um) <= 0
	movsd	%xmm10, %xmm11
	subsd	%xmm5, %xmm11		# up - s2
	movsd	%xmm5, %xmm13
	subsd	%xmm14, %xmm13		# s2 - um
	mulsd	%xmm13, %xmm11		# (up-s2)*(s2-um)
	comisd	.Lconst_0_0(%rip), %xmm11
	jg	.Lskip_clamp
	# (up-s2)*(s2-um) <= 0, so set both to s2
	movsd	%xmm5, (%r12)		# qp[7*i+v] = s2
	movsd	%xmm5, (%r10)		# qm[7*i+v] = s2
	jmp	.Ldone_store
.Lskip_clamp:
	movsd	%xmm10, (%r12)		# qp[7*i+v] = up
	movsd	%xmm14, (%r10)		# qm[7*i+v] = um
.Ldone_store:

	# Increment v
	addq	$1, %rcx
	cmpq	$7, %rcx
	jl	.Lvloop

	# After v loop, do density/pressure clamping
	# r8 = 56*i
	movq	%r10, %r8		# wait, r10 was overwritten. Let me recompute.
	# Actually r8 still holds 56*i from earlier in the loop body
	# But we used r8 in lea for output indices. Let me reload.
	movq	%rax, %r10
	imulq	$56, %r10		# r10 = 56*i

	# qp[7*i+0] (DENS) at offset 0
	movsd	(%r11, %r10), %xmm8
	comisd	%xmm0, %xmm8
	jnl	.Lno_dens_p
	movsd	%xmm0, (%r11, %r10)
.Lno_dens_p:
	# qp[7*i+4] (PRES) at offset 32
	movsd	32(%r11, %r10), %xmm8
	comisd	%xmm1, %xmm8
	jnl	.Lno_pres_p
	movsd	%xmm1, 32(%r11, %r10)
.Lno_pres_p:
	# qm[7*i+0] (DENS)
	movsd	(%r15, %r10), %xmm8
	comisd	%xmm0, %xmm8
	jnl	.Lno_dens_m
	movsd	%xmm0, (%r15, %r10)
.Lno_dens_m:
	# qm[7*i+4] (PRES)
	movsd	32(%r15, %r10), %xmm8
	comisd	%xmm1, %xmm8
	jnl	.Lno_pres_m
	movsd	%xmm1, 32(%r15, %r10)
.Lno_pres_m:

	# Increment i
	addq	$1, %rax
	cmpq	%r12, %rax
	jl	.Lloop_body

.Lend_func:
	addq	$160, %rsp
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	leave
	ret
	.size spark_weno, .-spark_weno
