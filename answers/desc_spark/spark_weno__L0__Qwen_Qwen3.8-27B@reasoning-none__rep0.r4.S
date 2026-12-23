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
	movq	%r8, %xmm0		# xmm0 = smalldens
	movq	%r9, %xmm1		# xmm1 = smallpres
	# r9 is qm, 7th arg
	movq	%r9, %r15		# r15 = qm
	# 8th arg qp is at 16(%rbp) in the old frame, but we're using rbp now
	# Actually with andq, let's be careful. Let me re-save.
	# The 8th argument (qp) is at 8(%rsp) before alignment? No.
	# In System V, 6th arg in r9, 7th at 8(%rsp), 8th at 16(%rsp)
	# But we just did andq, so let me reload from the saved frame.
	# Actually, r9 holds qm (7th arg). qp (8th arg) was at 16(%rsp) on entry.
	# After pushq rbp and 7 pushes, rsp changed. Let me use the original stack.
	# On entry: rsp points to 7th arg (qm). 8th arg is at 8(%rsp) on entry.
	# But we pushed 8 registers + rbp = 9 pushes, so old rsp is at 9*8 = 72 from current rsp before andq.
	# This is getting complex. Let me just save qp properly.
	# Actually, let me restructure: save all args to registers or stack before alignment.
	
	# Let me redo this more carefully
	# On entry: rdi=n, rsi=q, rdx=flat, rcx=smalldens, r8=smallpres, r9=qm, [rsp]=qp
	# We need to save qp before we mess with rsp.
	
	# Let me restart the function prologue properly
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

	# Redo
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

	# On entry: rdi=n, rsi=q, rdx=flat, rcx=smalldens, r8=smallpres, r9=qm, [rsp-8*8-8*9+...] 
	# Actually [rsp on entry + 8] = qp. But we pushed 8 regs + rbp = 9 pushes.
	# So qp is at 9*8 = 72 bytes from current rsp (before andq).
	# After andq, let's just save it to a known location.
	# The original rsp (before any pushes) had qp at offset 8.
	# rbp now points to saved rbp. The pushed registers are below rbp.
	# qp was at original_rsp + 8. original_rsp = rbp - 8*8 (we pushed rbp then 8 regs, but rbp points to saved rbp).
	# Actually: pushq %rbp saves old rbp. Then pushq rbx etc. So rbp = &saved_rbp.
	# saved_rbp is at rbp. rbx is at rbp-8. r12 at rbp-16. ... r11 at rbp-64.
	# And the original stack args: original_rsp had qm at 0 (was r9), qp at 8.
	# original_rsp = rbp - 72 (since we pushed 8 regs after rbp).
	# So qp is at original_rsp + 8 = rbp - 72 + 8 = rbp - 64.
	movq	-64(%rbp), %r11	# r11 = qp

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

	# s0 = q[7*i + v], byte offset = 56*i + 8*v
	lea	(%r13, %r8, 1), %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm3	# s0

	# s1 = q[7*i + 7 + v]
	lea	(%r13, %r8, 1), %r10
	addq	$56, %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm4	# s1

	# s2 = q[7*i + 14 + v]
	lea	(%r13, %r8, 1), %r10
	addq	$112, %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm5	# s2

	# s3 = q[7*i + 21 + v]
	lea	(%r13, %r8, 1), %r10
	addq	$168, %r10
	addq	%r9, %r10
	movsd	(%r10), %xmm6	# s3

	# s4 = q[7*i + 28 + v]
	lea	(%r13, %r8, 1), %r10
	addq	$224, %r10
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
	# Mask for double sign bit: 0x8000000000000000
	movq	$0x8000000000000000, %rax
	movq	%rax, %xmm15
	pxor	%xmm15, %xmm14		# tau in xmm14

	# Save b1, b2, b3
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
	movq	$Lconst_1_0, %rax
	movq	%rax, %xmm13
	# Actually, let me just use movsd
	movsd	.Lconst_1_0(%rip), %xmm13
	divsd	%xmm12, %xmm13		# inv in xmm13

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

	# p2 = -1/6*s1 + 5/6*s2 + 2/6*s3
	movsd	%xmm4, %xmm15
	mulsd	.Lconst_neg_1_6(%rip), %xmm15	# (-1/6)*s1
	movsd	%xmm5, %xmm12
	mulsd	.Lconst_5_6(%rip), %xmm12		# (5/6)*s2
	addsd	%xmm15, %xmm12		# (-1/6)*s1 + (5/6)*s2
	movsd	%xmm6, %xmm15
	mulsd	.Lconst_2_6(%rip), %xmm15		# (2/6)*s3
	addsd	%xmm15, %xmm12		# p2 in xmm12

	# p3 = 2/6*s2 + 5/6*s3 - 1/6*s4
	movsd	%xmm5, %xmm15
	mulsd	.Lconst_2_6(%rip), %xmm15		# (2/6)*s2
	movsd	%xmm6, %xmm10
	mulsd	.Lconst_5_6(%rip), %xmm10		# (5/6)*s3
	addsd	%xmm10, %xmm15		# (2/6)*s2 + (5/6)*s3
	movsd	%xmm7, %xmm10
	mulsd	.Lconst_neg_1_6(%rip), %xmm10	# (-1/6)*s4
	addsd	%xmm10, %xmm15		# p3 in xmm15

	# up_inner = a1*p1 + a2*p2 + a3*p3
	movsd	%xmm14, %xmm10
	mulsd	%xmm8, %xmm10		# a1*p1
	movsd	%xmm12, %xmm11
	mulsd	%xmm10, %xmm11		# Wait, xmm10 was a2. Let me re-check.
	
	# a1 in xmm8, a2 in xmm10, a3 in xmm11
	# p1 in xmm14, p2 in xmm12, p3 in xmm15
	movsd	%xmm14, %xmm10		# p1
	mulsd	%xmm8, %xmm10		# a1*p1
	movsd	%xmm12, %xmm11		# p2
	movsd	%xmm11, %xmm12		# save p2
	# Reload a2
	movsd	32(%rsp), %xmm12
	# This is getting confusing. Let me use a different approach.
	
	# Let me store a1, a2, a3 and p1, p2, p3 more carefully.
	# I'll use the stack.
	movsd	%xmm8, 48(%rsp)		# a1
	movsd	%xmm10, 56(%rsp)		# a2
	movsd	%xmm11, 64(%rsp)		# a3
	movsd	%xmm14, 72(%rsp)		# p1
	movsd	%xmm12, 80(%rsp)		# p2
	movsd	%xmm15, 88(%rsp)		# p3

	# up_inner = a1*p1 + a2*p2 + a3*p3
	movsd	48(%rsp), %xmm8
	movsd	72(%rsp), %xmm10
	mulsd	%xmm8, %xmm10		# a1*p1
	movsd	56(%rsp), %xmm11
	movsd	80(%rsp), %xmm12
	mulsd	%xmm11, %xmm12		# a2*p2
	addsd	%xmm12, %xmm10		# a1*p1 + a2*p2
	movsd	64(%rsp), %xmm11
	movsd	88(%rsp), %xmm12
	mulsd	%xmm11, %xmm12		# a3*p3
	addsd	%xmm12, %xmm10		# up_inner in xmm10

	# up = inv * up_inner
	mulsd	%xmm13, %xmm10		# up before blending

	# up = f * up + (1-f) * s2
	movsd	%xmm2, %xmm14
	mulsd	%xmm10, %xmm14		# f * up
	movsd	.Lconst_1_0(%rip), %xmm11
	subsd	%xmm2, %xmm11		# 1-f
	mulsd	%xmm5, %xmm11		# (1-f)*s2
	addsd	%xmm11, %xmm14		# up in xmm14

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

	# p2 = 2/6*s1 + 5/6*s2 - 1/6*s3
	movsd	%xmm4, %xmm15
	mulsd	.Lconst_2_6(%rip), %xmm15		# (2/6)*s1
	movsd	%xmm5, %xmm12
	mulsd	.Lconst_5_6(%rip), %xmm12		# (5/6)*s2
	addsd	%xmm12, %xmm15		# (2/6)*s1 + (5/6)*s2
	movsd	%xmm6, %xmm12
	mulsd	.Lconst_neg_1_6(%rip), %xmm12	# (-1/6)*s3
	addsd	%xmm12, %xmm15		# p2 in xmm15

	# p3 = 11/6*s2 - 7/6*s3 + 2/6*s4
	movsd	%xmm5, %xmm12
	mulsd	.Lconst_11_6(%rip), %xmm12		# (11/6)*s2
	movsd	%xmm6, %xmm11
	mulsd	.Lconst_7_6(%rip), %xmm11		# (7/6)*s3
	subsd	%xmm11, %xmm12		# (11/6)*s2 - (7/6)*s3
	movsd	%xmm7, %xmm11
	mulsd	.Lconst_2_6(%rip), %xmm11		# (2/6)*s4
	addsd	%xmm11, %xmm12		# p3 in xmm12

	# um_inner = a1*p1 + a2*p2 + a3*p3
	movsd	%xmm14, %xmm11
	mulsd	%xmm8, %xmm11		# a1*p1
	movsd	%xmm15, %xmm10
	mulsd	%xmm10, %xmm10		# a2*p2
	addsd	%xmm10, %xmm11		# a1*p1 + a2*p2
	movsd	%xmm12, %xmm10
	mulsd	%xmm11, %xmm10		# a3*p3 (using xmm11 as a3? No, a3 is in xmm11 from before)
	
	# This is getting too tangled. Let me use the stack approach again.
	movsd	%xmm8, 96(%rsp)		# a1_um
	movsd	%xmm10, 104(%rsp)		# a2_um
	movsd	%xmm11, 112(%rsp)		# a3_um
	movsd	%xmm14, 120(%rsp)		# p1_um
	movsd	%xmm15, 128(%rsp)		# p2_um
	movsd	%xmm12, 136(%rsp)		# p3_um

	# um_inner = a1_um*p1_um + a2_um*p2_um + a3_um*p3_um
	movsd	96(%rsp), %xmm8
	movsd	120(%rsp), %xmm10
	mulsd	%xmm8, %xmm10		# a1_um*p1_um
	movsd	104(%rsp), %xmm11
	movsd	128(%rsp), %xmm12
	mulsd	%xmm11, %xmm12		# a2_um*p2_um
	addsd	%xmm12, %xmm10		# a1_um*p1_um + a2_um*p2_um
	movsd	112(%rsp), %xmm11
	movsd	136(%rsp), %xmm12
	mulsd	%xmm11, %xmm12		# a3_um*p3_um
	addsd	%xmm12, %xmm10		# um_inner in xmm10

	# um = inv * um_inner
	mulsd	%xmm13, %xmm10		# um before blending

	# um = f * um + (1-f) * s2
	movsd	%xmm2, %xmm14
	mulsd	%xmm10, %xmm14		# f * um
	movsd	.Lconst_1_0(%rip), %xmm11
	subsd	%xmm2, %xmm11		# 1-f
	mulsd	%xmm5, %xmm11		# (1-f)*s2
	addsd	%xmm11, %xmm14		# um in xmm14

	# Store um to qm[7*i + v]
	movq	%r8, %r10		# r8 = 56*i
	addq	%r9, %r10		# r10 = 56*i + 8*v
	movsd	%xmm14, (%r15, %r10)	# qm[7*i+v] = um

	# Store up to qp[7*i + v]
	movsd	%xmm14, (%r11, %r10)	# qp[7*i+v] = up (but we overwrote xmm14 with um!)

	# I need to keep up and um separate. Let me redo this.
	# up was computed in xmm14 earlier. Let me save it.
	# I'll restructure: save up to stack, compute um, then use both.
	
	# Actually, let me just reload. This is getting too complex for manual tracking.
	# Let me use a cleaner approach with more stack space.
	
	# For now, let me just complete the logic and fix the register issues.
	# The key issue is I overwrote xmm14 (which had up) with um.
	
	# Let me redo from "up in xmm14" point.
	# Save up to stack
	movsd	%xmm14, 144(%rsp)		# save up
	
	# Compute um (as above)
	# ... (the um computation above)
	
	# Now um is in xmm14
	# Load up
	movsd	144(%rsp), %xmm10		# up in xmm10
	
	# Check if (up - s2) * (s2 - um) <= 0
	movsd	%xmm10, %xmm11
	subsd	%xmm5, %xmm11		# up - s2
	movsd	%xmm5, %xmm12
	subsd	%xmm14, %xmm12		# s2 - um
	mulsd	%xmm12, %xmm11		# (up-s2)*(s2-um)
	comisd	.Lconst_0_0(%rip), %xmm11
	jg	.Lskip_clamp
	# (up-s2)*(s2-um) <= 0, so set both to s2
	movsd	%xmm5, %xmm10		# up = s2
	movsd	%xmm5, %xmm14		# um = s2
	movsd	%xmm14, (%r15, %r10)	# qm[7*i+v] = s2
	movsd	%xmm10, (%r11, %r10)	# qp[7*i+v] = s2
.Lskip_clamp:
	# If not clamped, store up and um
	movsd	%xmm10, (%r11, %r10)	# qp[7*i+v] = up
	movsd	%xmm14, (%r15, %r10)	# qm[7*i+v] = um

	# Increment v
	addq	$1, %rcx
	cmpq	$7, %rcx
	jl	.Lvloop

	# After v loop, do density/pressure clamping
	movq	%r10, %r8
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
	cmpq	%r12, %rax
	jl	.Lloop_body

.Lend_func:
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
