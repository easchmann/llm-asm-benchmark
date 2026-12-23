# spark_weno - WENO-Z 5th order reconstruction
# System V calling convention, x86-64 Linux
# rdi = n, rsi = q, rdx = flat, rcx = smalldens, r8 = smallpres, r9 = qm, [rsp+8] = qp

	.text
	.globl spark_weno
	.type spark_weno, @function
	.section .rodata
	.align 8
.Lc0:		.double 0.0
.Lc01:		.double 0.1
.Lc025:	.double 0.25
.Lc03:		.double 0.3
.Lc06:		.double 0.6
.Lc1:		.double 1.0
.Lc2:		.double 2.0
.Lc3:		.double 3.0
.Lc4:		.double 4.0
.Lc5:		.double 5.0
.Lc7:		.double 7.0
.Lc11:		.double 11.0
.Lc1312:	.double 10.833333333333334
.Lcinv6:	.double 0.1666666666666667
.Lceps:		.double 1.0e-36
	.text

spark_weno:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	subq	$16, %rsp

	# Save qp (7th arg) to rbx
	movq	[rbp+16], %rbx

	# r11 = n
	movq	%rdi, %r11
	# r10 = i (loop counter)
	movq	$0, %r10

.Lloop_start:
	cmpq	%r11, %r10
	jge	.Ldone

	# rsi = q, rdx = flat, r9 = qm, rbx = qp
	# r12 = flat[i]
	movq	%rdx, %r12
	movq	%r10, %rax
	imulq	$8, %rax
	movsd	(%r12, %rax), %xmm0	# xmm0 = flat[i]

	# Compute base offset for q: 7*i
	movq	%r10, %rax
	imulq	$7, %rax
	# r13 = q + 7*i*8 (byte offset)
	movq	%rsi, %r13
	movq	%rax, %r14
	shlq	$3, %r14		# * 8 for byte offset
	addq	%r13, %r14		# r14 = q + 7*i*8

	# r15 = qm + 7*i*8
	movq	%r9, %r15
	movq	%rax, %r12
	shlq	$3, %r12
	addq	%r15, %r12		# r12 = qm + 7*i*8

	# qp + 7*i*8
	movq	%rbx, %rax
	movq	%r10, %r13
	imulq	$7, %r13
	shlq	$3, %r13
	addq	%rax, %r13		# r13 = qp + 7*i*8

	# Process v=0 (density)
	# s0 = q[7*i + 0], s1 = q[7*(i+1) + 0], ..., s4 = q[7*(i+4) + 0]
	movsd	(%r14), %xmm1		# s0
	movsd	8(%r14), %xmm2		# s1
	movsd	16(%r14), %xmm3	# s2
	movsd	24(%r14), %xmm4	# s3
	movsd	32(%r14), %xmm5	# s4

	# b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
	movsd	%xmm2, %xmm6
	mulsd	%.Lc2, %xmm6
	movsd	%xmm1, %xmm7
	subsd	%xmm6, %xmm7
	addsd	%xmm3, %xmm7
	movsd	%xmm7, %xmm6
	mulsd	%xmm7, %xmm6
	mulsd	%.Lc1312, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	%.Lc4, %xmm7
	movsd	%xmm1, %xmm8
	subsd	%xmm7, %xmm8
	movsd	%xmm3, %xmm7
	mulsd	%.Lc3, %xmm7
	addsd	%xmm7, %xmm8
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc025, %xmm7
	addsd	%xmm7, %xmm6		# b1

	# b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
	movsd	%xmm3, %xmm7
	mulsd	%.Lc2, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm7, %xmm8
	addsd	%xmm4, %xmm8
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc1312, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm4, %xmm8
	movsd	%xmm8, %xmm9
	mulsd	%xmm8, %xmm9
	mulsd	%.Lc025, %xmm9
	addsd	%xmm9, %xmm7		# b2

	# b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
	movsd	%xmm4, %xmm8
	mulsd	%.Lc2, %xmm8
	movsd	%xmm3, %xmm9
	subsd	%xmm8, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, %xmm8
	mulsd	%xmm9, %xmm8
	mulsd	%.Lc1312, %xmm8
	movsd	%xmm3, %xmm9
	mulsd	%.Lc3, %xmm9
	movsd	%xmm4, %xmm10
	mulsd	%.Lc4, %xmm10
	subsd	%xmm10, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, %xmm10
	mulsd	%xmm9, %xmm10
	mulsd	%.Lc025, %xmm10
	addsd	%xmm10, %xmm8		# b3

	# tau = |b1 - b3|
	movsd	%xmm6, %xmm9
	subsd	%xmm8, %xmm9
	movq	%xmm9, %rax
	andq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm9		# tau

	# c1 = 1 + tau/(b1 + eps)
	movsd	%xmm6, %xmm10
	addsd	%.Lceps, %xmm10
	movsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%.Lc1, %xmm10
	addsd	%xmm11, %xmm10	# c1

	# c2 = 1 + tau/(b2 + eps)
	movsd	%xmm7, %xmm11
	addsd	%.Lceps, %xmm11
	movsd	%xmm9, %xmm12
	divsd	%xmm11, %xmm12
	movsd	%.Lc1, %xmm11
	addsd	%xmm12, %xmm11	# c2

	# c3 = 1 + tau/(b3 + eps)
	movsd	%xmm8, %xmm12
	addsd	%.Lceps, %xmm12
	movsd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13
	movsd	%.Lc1, %xmm12
	addsd	%xmm13, %xmm12	# c3

	# Right weights: 0.1*c1, 0.6*c2, 0.3*c3
	movsd	%xmm10, %xmm13
	mulsd	%.Lc01, %xmm13	# w1r
	movsd	%xmm11, %xmm14
	mulsd	%.Lc06, %xmm14	# w2r
	movsd	%xmm12, %xmm15
	mulsd	%.Lc03, %xmm15	# w3r

	movsd	%xmm13, %xmm10
	addsd	%xmm14, %xmm10
	addsd	%xmm15, %xmm10	# sum
	divsd	%xmm10, %xmm13
	divsd	%xmm10, %xmm14
	divsd	%xmm10, %xmm15	# normalized right weights

	# Right candidates
	movsd	%xmm1, %xmm10
	mulsd	%.Lc2, %xmm10
	movsd	%xmm2, %xmm11
	mulsd	%.Lc7, %xmm11
	subsd	%xmm11, %xmm10
	movsd	%xmm3, %xmm11
	mulsd	%.Lc11, %xmm11
	addsd	%xmm11, %xmm10
	mulsd	%.Lcinv6, %xmm10	# r1

	movsd	%xmm2, %xmm11
	movq	%xmm11, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm11		# -s1
	movsd	%xmm3, %xmm12
	mulsd	%.Lc5, %xmm12
	addsd	%xmm12, %xmm11
	movsd	%xmm4, %xmm12
	mulsd	%.Lc2, %xmm12
	addsd	%xmm12, %xmm11
	mulsd	%.Lcinv6, %xmm11	# r2

	movsd	%xmm3, %xmm12
	mulsd	%.Lc2, %xmm12
	movsd	%xmm4, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm5, %xmm13
	movq	%xmm13, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm13		# -s4
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12	# r3

	movsd	%xmm10, %xmm13
	mulsd	%xmm13, %xmm13
	movsd	%xmm11, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm14, %xmm13
	addsd	%xmm15, %xmm13	# right

	# Left weights: 0.3*c1, 0.6*c2, 0.1*c3
	movsd	%xmm10, %xmm14
	mulsd	%.Lc03, %xmm14	# w1l
	movsd	%xmm11, %xmm15
	mulsd	%.Lc06, %xmm15	# w2l
	movsd	%xmm12, %xmm10
	mulsd	%.Lc01, %xmm10	# w3l

	movsd	%xmm14, %xmm11
	addsd	%xmm15, %xmm11
	addsd	%xmm10, %xmm11	# sum
	divsd	%xmm11, %xmm14
	divsd	%xmm11, %xmm15
	divsd	%xmm11, %xmm10	# normalized left weights

	# Left candidates
	movsd	%xmm1, %xmm12
	movq	%xmm12, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm12		# -s0
	movsd	%xmm2, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%.Lc2, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12	# l1

	movsd	%xmm2, %xmm13
	mulsd	%.Lc2, %xmm13
	movsd	%xmm3, %xmm14
	mulsd	%.Lc5, %xmm14
	addsd	%xmm14, %xmm13
	movsd	%xmm4, %xmm14
	movq	%xmm14, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm14		# -s3
	addsd	%xmm14, %xmm13
	mulsd	%.Lcinv6, %xmm13	# l2

	movsd	%xmm3, %xmm14
	mulsd	%.Lc11, %xmm14
	movsd	%xmm4, %xmm15
	mulsd	%.Lc7, %xmm15
	subsd	%xmm15, %xmm14
	movsd	%xmm5, %xmm15
	mulsd	%.Lc2, %xmm15
	addsd	%xmm15, %xmm14
	mulsd	%.Lcinv6, %xmm14	# l3

	movsd	%xmm12, %xmm15
	mulsd	%xmm14, %xmm15
	movsd	%xmm13, %xmm10
	mulsd	%xmm15, %xmm10
	addsd	%xmm10, %xmm15
	movsd	%xmm14, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm15	# left

	# Mix with flat
	movsd	%xmm13, %xmm10
	mulsd	%xmm0, %xmm10
	movsd	%xmm3, %xmm11
	movsd	%.Lc1, %xmm12
	subsd	%xmm0, %xmm12
	mulsd	%xmm12, %xmm11
	addsd	%xmm11, %xmm10	# right_mixed

	movsd	%xmm15, %xmm11
	mulsd	%xmm0, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%xmm12, %xmm12
	addsd	%xmm12, %xmm11	# left_mixed (wrong, need (1-flat)*s2)

	# Redo left_mixed
	movsd	%xmm15, %xmm11
	mulsd	%xmm0, %xmm11
	movsd	%.Lc1, %xmm12
	subsd	%xmm0, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%xmm12, %xmm13
	addsd	%xmm13, %xmm11	# left_mixed

	# Check: (right - s2) * (s2 - left) <= 0
	movsd	%xmm10, %xmm12
	subsd	%xmm3, %xmm12
	movsd	%xmm3, %xmm13
	subsd	%xmm11, %xmm13
	mulsd	%xmm13, %xmm12
	comisd	%.Lc0, %xmm12
	jle	.Lboth_s2_v0

	movsd	%xmm10, %xmm13
	movsd	%xmm11, %xmm14
	jmp	.Lstore_v0

.Lboth_s2_v0:
	movsd	%xmm3, %xmm13
	movsd	%xmm3, %xmm14

.Lstore_v0:
	movsd	%xmm14, (%r12)		# qm[7*i+0] = left
	movsd	%xmm13, (%r13)		# qp[7*i+0] = right

	# Process v=1 (x-velocity)
	movsd	1(%r14), %xmm1
	movsd	9(%r14), %xmm2
	movsd	17(%r14), %xmm3
	movsd	25(%r14), %xmm4
	movsd	33(%r14), %xmm5

	# b1
	movsd	%xmm2, %xmm6
	mulsd	%.Lc2, %xmm6
	movsd	%xmm1, %xmm7
	subsd	%xmm6, %xmm7
	addsd	%xmm3, %xmm7
	movsd	%xmm7, %xmm6
	mulsd	%xmm7, %xmm6
	mulsd	%.Lc1312, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	%.Lc4, %xmm7
	movsd	%xmm1, %xmm8
	subsd	%xmm7, %xmm8
	movsd	%xmm3, %xmm7
	mulsd	%.Lc3, %xmm7
	addsd	%xmm7, %xmm8
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc025, %xmm7
	addsd	%xmm7, %xmm6

	# b2
	movsd	%xmm3, %xmm7
	mulsd	%.Lc2, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm7, %xmm8
	addsd	%xmm4, %xmm8
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc1312, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm4, %xmm8
	movsd	%xmm8, %xmm9
	mulsd	%xmm8, %xmm9
	mulsd	%.Lc025, %xmm9
	addsd	%xmm9, %xmm7

	# b3
	movsd	%xmm4, %xmm8
	mulsd	%.Lc2, %xmm8
	movsd	%xmm3, %xmm9
	subsd	%xmm8, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, %xmm8
	mulsd	%xmm9, %xmm8
	mulsd	%.Lc1312, %xmm8
	movsd	%xmm3, %xmm9
	mulsd	%.Lc3, %xmm9
	movsd	%xmm4, %xmm10
	mulsd	%.Lc4, %xmm10
	subsd	%xmm10, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, %xmm10
	mulsd	%xmm9, %xmm10
	mulsd	%.Lc025, %xmm10
	addsd	%xmm10, %xmm8

	# tau
	movsd	%xmm6, %xmm9
	subsd	%xmm8, %xmm9
	movq	%xmm9, %rax
	andq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm9

	# c1, c2, c3
	movsd	%xmm6, %xmm10
	addsd	%.Lceps, %xmm10
	movsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%.Lc1, %xmm10
	addsd	%xmm11, %xmm10

	movsd	%xmm7, %xmm11
	addsd	%.Lceps, %xmm11
	movsd	%xmm9, %xmm12
	divsd	%xmm11, %xmm12
	movsd	%.Lc1, %xmm11
	addsd	%xmm12, %xmm11

	movsd	%xmm8, %xmm12
	addsd	%.Lceps, %xmm12
	movsd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13
	movsd	%.Lc1, %xmm12
	addsd	%xmm13, %xmm12

	# Right weights
	movsd	%xmm10, %xmm13
	mulsd	%.Lc01, %xmm13
	movsd	%xmm11, %xmm14
	mulsd	%.Lc06, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%.Lc03, %xmm15
	movsd	%xmm13, %xmm10
	addsd	%xmm14, %xmm10
	addsd	%xmm15, %xmm10
	divsd	%xmm10, %xmm13
	divsd	%xmm10, %xmm14
	divsd	%xmm10, %xmm15

	# Right candidates
	movsd	%xmm1, %xmm10
	mulsd	%.Lc2, %xmm10
	movsd	%xmm2, %xmm11
	mulsd	%.Lc7, %xmm11
	subsd	%xmm11, %xmm10
	movsd	%xmm3, %xmm11
	mulsd	%.Lc11, %xmm11
	addsd	%xmm11, %xmm10
	mulsd	%.Lcinv6, %xmm10

	movsd	%xmm2, %xmm11
	movq	%xmm11, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%.Lc5, %xmm12
	addsd	%xmm12, %xmm11
	movsd	%xmm4, %xmm12
	mulsd	%.Lc2, %xmm12
	addsd	%xmm12, %xmm11
	mulsd	%.Lcinv6, %xmm11

	movsd	%xmm3, %xmm12
	mulsd	%.Lc2, %xmm12
	movsd	%xmm4, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm5, %xmm13
	movq	%xmm13, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12

	movsd	%xmm10, %xmm13
	mulsd	%xmm13, %xmm13
	movsd	%xmm11, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm14, %xmm13
	addsd	%xmm15, %xmm13

	# Left weights
	movsd	%xmm10, %xmm14
	mulsd	%.Lc03, %xmm14
	movsd	%xmm11, %xmm15
	mulsd	%.Lc06, %xmm15
	movsd	%xmm12, %xmm10
	mulsd	%.Lc01, %xmm10
	movsd	%xmm14, %xmm11
	addsd	%xmm15, %xmm11
	addsd	%xmm10, %xmm11
	divsd	%xmm11, %xmm14
	divsd	%xmm11, %xmm15
	divsd	%xmm11, %xmm10

	# Left candidates
	movsd	%xmm1, %xmm12
	movq	%xmm12, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm12
	movsd	%xmm2, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%.Lc2, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12

	movsd	%xmm2, %xmm13
	mulsd	%.Lc2, %xmm13
	movsd	%xmm3, %xmm14
	mulsd	%.Lc5, %xmm14
	addsd	%xmm14, %xmm13
	movsd	%xmm4, %xmm14
	movq	%xmm14, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm14
	addsd	%xmm14, %xmm13
	mulsd	%.Lcinv6, %xmm13

	movsd	%xmm3, %xmm14
	mulsd	%.Lc11, %xmm14
	movsd	%xmm4, %xmm15
	mulsd	%.Lc7, %xmm15
	subsd	%xmm15, %xmm14
	movsd	%xmm5, %xmm15
	mulsd	%.Lc2, %xmm15
	addsd	%xmm15, %xmm14
	mulsd	%.Lcinv6, %xmm14

	movsd	%xmm12, %xmm15
	mulsd	%xmm14, %xmm15
	movsd	%xmm13, %xmm10
	mulsd	%xmm15, %xmm10
	addsd	%xmm10, %xmm15
	movsd	%xmm14, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm15

	# Mix
	movsd	%xmm13, %xmm10
	mulsd	%xmm0, %xmm10
	movsd	%.Lc1, %xmm11
	subsd	%xmm0, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%xmm11, %xmm12
	addsd	%xmm12, %xmm10

	movsd	%xmm15, %xmm11
	mulsd	%xmm0, %xmm11
	movsd	%.Lc1, %xmm12
	subsd	%xmm0, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%xmm12, %xmm13
	addsd	%xmm13, %xmm11

	# Check
	movsd	%xmm10, %xmm12
	subsd	%xmm3, %xmm12
	movsd	%xmm3, %xmm13
	subsd	%xmm11, %xmm13
	mulsd	%xmm13, %xmm12
	comisd	%.Lc0, %xmm12
	jle	.Lboth_s2_v1

	movsd	%xmm10, %xmm13
	movsd	%xmm11, %xmm14
	jmp	.Lstore_v1

.Lboth_s2_v1:
	movsd	%xmm3, %xmm13
	movsd	%xmm3, %xmm14

.Lstore_v1:
	movsd	%xmm14, 8(%r12)
	movsd	%xmm13, 8(%r13)

	# v=2
	movsd	2(%r14), %xmm1
	movsd	10(%r14), %xmm2
	movsd	18(%r14), %xmm3
	movsd	26(%r14), %xmm4
	movsd	34(%r14), %xmm5
	movsd	%xmm2, %xmm6
	mulsd	%.Lc2, %xmm6
	movsd	%xmm1, %xmm7
	subsd	%xmm6, %xmm7
	addsd	%xmm3, %xmm7
	movsd	%xmm7, %xmm6
	mulsd	%xmm7, %xmm6
	mulsd	%.Lc1312, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	%.Lc4, %xmm7
	movsd	%xmm1, %xmm8
	subsd	%xmm7, %xmm8
	movsd	%xmm3, %xmm7
	mulsd	%.Lc3, %xmm7
	addsd	%xmm7, %xmm8
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc025, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	%.Lc2, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm7, %xmm8
	addsd	%xmm4, %xmm8
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc1312, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm4, %xmm8
	movsd	%xmm8, %xmm9
	mulsd	%xmm8, %xmm9
	mulsd	%.Lc025, %xmm9
	addsd	%xmm9, %xmm7
	movsd	%xmm4, %xmm8
	mulsd	%.Lc2, %xmm8
	movsd	%xmm3, %xmm9
	subsd	%xmm8, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, %xmm8
	mulsd	%xmm9, %xmm8
	mulsd	%.Lc1312, %xmm8
	movsd	%xmm3, %xmm9
	mulsd	%.Lc3, %xmm9
	movsd	%xmm4, %xmm10
	mulsd	%.Lc4, %xmm10
	subsd	%xmm10, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, %xmm10
	mulsd	%xmm9, %xmm10
	mulsd	%.Lc025, %xmm10
	addsd	%xmm10, %xmm8
	movsd	%xmm6, %xmm9
	subsd	%xmm8, %xmm9
	movq	%xmm9, %rax
	andq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm9
	movsd	%xmm6, %xmm10
	addsd	%.Lceps, %xmm10
	movsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%.Lc1, %xmm10
	addsd	%xmm11, %xmm10
	movsd	%xmm7, %xmm11
	addsd	%.Lceps, %xmm11
	movsd	%xmm9, %xmm12
	divsd	%xmm11, %xmm12
	movsd	%.Lc1, %xmm11
	addsd	%xmm12, %xmm11
	movsd	%xmm8, %xmm12
	addsd	%.Lceps, %xmm12
	movsd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13
	movsd	%.Lc1, %xmm12
	addsd	%xmm13, %xmm12
	movsd	%xmm10, %xmm13
	mulsd	%.Lc01, %xmm13
	movsd	%xmm11, %xmm14
	mulsd	%.Lc06, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%.Lc03, %xmm15
	movsd	%xmm13, %xmm10
	addsd	%xmm14, %xmm10
	addsd	%xmm15, %xmm10
	divsd	%xmm10, %xmm13
	divsd	%xmm10, %xmm14
	divsd	%xmm10, %xmm15
	movsd	%xmm1, %xmm10
	mulsd	%.Lc2, %xmm10
	movsd	%xmm2, %xmm11
	mulsd	%.Lc7, %xmm11
	subsd	%xmm11, %xmm10
	movsd	%xmm3, %xmm11
	mulsd	%.Lc11, %xmm11
	addsd	%xmm11, %xmm10
	mulsd	%.Lcinv6, %xmm10
	movsd	%xmm2, %xmm11
	movq	%xmm11, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%.Lc5, %xmm12
	addsd	%xmm12, %xmm11
	movsd	%xmm4, %xmm12
	mulsd	%.Lc2, %xmm12
	addsd	%xmm12, %xmm11
	mulsd	%.Lcinv6, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%.Lc2, %xmm12
	movsd	%xmm4, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm5, %xmm13
	movq	%xmm13, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12
	movsd	%xmm10, %xmm13
	mulsd	%xmm13, %xmm13
	movsd	%xmm11, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm14, %xmm13
	addsd	%xmm15, %xmm13
	movsd	%xmm10, %xmm14
	mulsd	%.Lc03, %xmm14
	movsd	%xmm11, %xmm15
	mulsd	%.Lc06, %xmm15
	movsd	%xmm12, %xmm10
	mulsd	%.Lc01, %xmm10
	movsd	%xmm14, %xmm11
	addsd	%xmm15, %xmm11
	addsd	%xmm10, %xmm11
	divsd	%xmm11, %xmm14
	divsd	%xmm11, %xmm15
	divsd	%xmm11, %xmm10
	movsd	%xmm1, %xmm12
	movq	%xmm12, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm12
	movsd	%xmm2, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%.Lc2, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12
	movsd	%xmm2, %xmm13
	mulsd	%.Lc2, %xmm13
	movsd	%xmm3, %xmm14
	mulsd	%.Lc5, %xmm14
	addsd	%xmm14, %xmm13
	movsd	%xmm4, %xmm14
	movq	%xmm14, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm14
	addsd	%xmm14, %xmm13
	mulsd	%.Lcinv6, %xmm13
	movsd	%xmm3, %xmm14
	mulsd	%.Lc11, %xmm14
	movsd	%xmm4, %xmm15
	mulsd	%.Lc7, %xmm15
	subsd	%xmm15, %xmm14
	movsd	%xmm5, %xmm15
	mulsd	%.Lc2, %xmm15
	addsd	%xmm15, %xmm14
	mulsd	%.Lcinv6, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%xmm14, %xmm15
	movsd	%xmm13, %xmm10
	mulsd	%xmm15, %xmm10
	addsd	%xmm10, %xmm15
	movsd	%xmm14, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm15
	movsd	%xmm13, %xmm10
	mulsd	%xmm0, %xmm10
	movsd	%.Lc1, %xmm11
	subsd	%xmm0, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%xmm11, %xmm12
	addsd	%xmm12, %xmm10
	movsd	%xmm15, %xmm11
	mulsd	%xmm0, %xmm11
	movsd	%.Lc1, %xmm12
	subsd	%xmm0, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%xmm12, %xmm13
	addsd	%xmm13, %xmm11
	movsd	%xmm10, %xmm12
	subsd	%xmm3, %xmm12
	movsd	%xmm3, %xmm13
	subsd	%xmm11, %xmm13
	mulsd	%xmm13, %xmm12
	comisd	%.Lc0, %xmm12
	jle	.Lboth_s2_v2
	movsd	%xmm10, %xmm13
	movsd	%xmm11, %xmm14
	jmp	.Lstore_v2
.Lboth_s2_v2:
	movsd	%xmm3, %xmm13
	movsd	%xmm3, %xmm14
.Lstore_v2:
	movsd	%xmm14, 16(%r12)
	movsd	%xmm13, 16(%r13)

	# v=3
	movsd	3(%r14), %xmm1
	movsd	11(%r14), %xmm2
	movsd	19(%r14), %xmm3
	movsd	27(%r14), %xmm4
	movsd	35(%r14), %xmm5
	movsd	%xmm2, %xmm6
	mulsd	%.Lc2, %xmm6
	movsd	%xmm1, %xmm7
	subsd	%xmm6, %xmm7
	addsd	%xmm3, %xmm7
	movsd	%xmm7, %xmm6
	mulsd	%xmm7, %xmm6
	mulsd	%.Lc1312, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	%.Lc4, %xmm7
	movsd	%xmm1, %xmm8
	subsd	%xmm7, %xmm8
	movsd	%xmm3, %xmm7
	mulsd	%.Lc3, %xmm7
	addsd	%xmm7, %xmm8
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc025, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	%.Lc2, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm7, %xmm8
	addsd	%xmm4, %xmm8
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc1312, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm4, %xmm8
	movsd	%xmm8, %xmm9
	mulsd	%xmm8, %xmm9
	mulsd	%.Lc025, %xmm9
	addsd	%xmm9, %xmm7
	movsd	%xmm4, %xmm8
	mulsd	%.Lc2, %xmm8
	movsd	%xmm3, %xmm9
	subsd	%xmm8, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, %xmm8
	mulsd	%xmm9, %xmm8
	mulsd	%.Lc1312, %xmm8
	movsd	%xmm3, %xmm9
	mulsd	%.Lc3, %xmm9
	movsd	%xmm4, %xmm10
	mulsd	%.Lc4, %xmm10
	subsd	%xmm10, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, %xmm10
	mulsd	%xmm9, %xmm10
	mulsd	%.Lc025, %xmm10
	addsd	%xmm10, %xmm8
	movsd	%xmm6, %xmm9
	subsd	%xmm8, %xmm9
	movq	%xmm9, %rax
	andq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm9
	movsd	%xmm6, %xmm10
	addsd	%.Lceps, %xmm10
	movsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%.Lc1, %xmm10
	addsd	%xmm11, %xmm10
	movsd	%xmm7, %xmm11
	addsd	%.Lceps, %xmm11
	movsd	%xmm9, %xmm12
	divsd	%xmm11, %xmm12
	movsd	%.Lc1, %xmm11
	addsd	%xmm12, %xmm11
	movsd	%xmm8, %xmm12
	addsd	%.Lceps, %xmm12
	movsd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13
	movsd	%.Lc1, %xmm12
	addsd	%xmm13, %xmm12
	movsd	%xmm10, %xmm13
	mulsd	%.Lc01, %xmm13
	movsd	%xmm11, %xmm14
	mulsd	%.Lc06, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%.Lc03, %xmm15
	movsd	%xmm13, %xmm10
	addsd	%xmm14, %xmm10
	addsd	%xmm15, %xmm10
	divsd	%xmm10, %xmm13
	divsd	%xmm10, %xmm14
	divsd	%xmm10, %xmm15
	movsd	%xmm1, %xmm10
	mulsd	%.Lc2, %xmm10
	movsd	%xmm2, %xmm11
	mulsd	%.Lc7, %xmm11
	subsd	%xmm11, %xmm10
	movsd	%xmm3, %xmm11
	mulsd	%.Lc11, %xmm11
	addsd	%xmm11, %xmm10
	mulsd	%.Lcinv6, %xmm10
	movsd	%xmm2, %xmm11
	movq	%xmm11, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%.Lc5, %xmm12
	addsd	%xmm12, %xmm11
	movsd	%xmm4, %xmm12
	mulsd	%.Lc2, %xmm12
	addsd	%xmm12, %xmm11
	mulsd	%.Lcinv6, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%.Lc2, %xmm12
	movsd	%xmm4, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm5, %xmm13
	movq	%xmm13, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12
	movsd	%xmm10, %xmm13
	mulsd	%xmm13, %xmm13
	movsd	%xmm11, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm14, %xmm13
	addsd	%xmm15, %xmm13
	movsd	%xmm10, %xmm14
	mulsd	%.Lc03, %xmm14
	movsd	%xmm11, %xmm15
	mulsd	%.Lc06, %xmm15
	movsd	%xmm12, %xmm10
	mulsd	%.Lc01, %xmm10
	movsd	%xmm14, %xmm11
	addsd	%xmm15, %xmm11
	addsd	%xmm10, %xmm11
	divsd	%xmm11, %xmm14
	divsd	%xmm11, %xmm15
	divsd	%xmm11, %xmm10
	movsd	%xmm1, %xmm12
	movq	%xmm12, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm12
	movsd	%xmm2, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%.Lc2, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12
	movsd	%xmm2, %xmm13
	mulsd	%.Lc2, %xmm13
	movsd	%xmm3, %xmm14
	mulsd	%.Lc5, %xmm14
	addsd	%xmm14, %xmm13
	movsd	%xmm4, %xmm14
	movq	%xmm14, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm14
	addsd	%xmm14, %xmm13
	mulsd	%.Lcinv6, %xmm13
	movsd	%xmm3, %xmm14
	mulsd	%.Lc11, %xmm14
	movsd	%xmm4, %xmm15
	mulsd	%.Lc7, %xmm15
	subsd	%xmm15, %xmm14
	movsd	%xmm5, %xmm15
	mulsd	%.Lc2, %xmm15
	addsd	%xmm15, %xmm14
	mulsd	%.Lcinv6, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%xmm14, %xmm15
	movsd	%xmm13, %xmm10
	mulsd	%xmm15, %xmm10
	addsd	%xmm10, %xmm15
	movsd	%xmm14, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm15
	movsd	%xmm13, %xmm10
	mulsd	%xmm0, %xmm10
	movsd	%.Lc1, %xmm11
	subsd	%xmm0, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%xmm11, %xmm12
	addsd	%xmm12, %xmm10
	movsd	%xmm15, %xmm11
	mulsd	%xmm0, %xmm11
	movsd	%.Lc1, %xmm12
	subsd	%xmm0, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%xmm12, %xmm13
	addsd	%xmm13, %xmm11
	movsd	%xmm10, %xmm12
	subsd	%xmm3, %xmm12
	movsd	%xmm3, %xmm13
	subsd	%xmm11, %xmm13
	mulsd	%xmm13, %xmm12
	comisd	%.Lc0, %xmm12
	jle	.Lboth_s2_v3
	movsd	%xmm10, %xmm13
	movsd	%xmm11, %xmm14
	jmp	.Lstore_v3
.Lboth_s2_v3:
	movsd	%xmm3, %xmm13
	movsd	%xmm3, %xmm14
.Lstore_v3:
	movsd	%xmm14, 24(%r12)
	movsd	%xmm13, 24(%r13)

	# v=4 (pressure)
	movsd	4(%r14), %xmm1
	movsd	12(%r14), %xmm2
	movsd	20(%r14), %xmm3
	movsd	28(%r14), %xmm4
	movsd	36(%r14), %xmm5
	movsd	%xmm2, %xmm6
	mulsd	%.Lc2, %xmm6
	movsd	%xmm1, %xmm7
	subsd	%xmm6, %xmm7
	addsd	%xmm3, %xmm7
	movsd	%xmm7, %xmm6
	mulsd	%xmm7, %xmm6
	mulsd	%.Lc1312, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	%.Lc4, %xmm7
	movsd	%xmm1, %xmm8
	subsd	%xmm7, %xmm8
	movsd	%xmm3, %xmm7
	mulsd	%.Lc3, %xmm7
	addsd	%xmm7, %xmm8
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc025, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	%.Lc2, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm7, %xmm8
	addsd	%xmm4, %xmm8
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc1312, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm4, %xmm8
	movsd	%xmm8, %xmm9
	mulsd	%xmm8, %xmm9
	mulsd	%.Lc025, %xmm9
	addsd	%xmm9, %xmm7
	movsd	%xmm4, %xmm8
	mulsd	%.Lc2, %xmm8
	movsd	%xmm3, %xmm9
	subsd	%xmm8, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, %xmm8
	mulsd	%xmm9, %xmm8
	mulsd	%.Lc1312, %xmm8
	movsd	%xmm3, %xmm9
	mulsd	%.Lc3, %xmm9
	movsd	%xmm4, %xmm10
	mulsd	%.Lc4, %xmm10
	subsd	%xmm10, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, %xmm10
	mulsd	%xmm9, %xmm10
	mulsd	%.Lc025, %xmm10
	addsd	%xmm10, %xmm8
	movsd	%xmm6, %xmm9
	subsd	%xmm8, %xmm9
	movq	%xmm9, %rax
	andq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm9
	movsd	%xmm6, %xmm10
	addsd	%.Lceps, %xmm10
	movsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%.Lc1, %xmm10
	addsd	%xmm11, %xmm10
	movsd	%xmm7, %xmm11
	addsd	%.Lceps, %xmm11
	movsd	%xmm9, %xmm12
	divsd	%xmm11, %xmm12
	movsd	%.Lc1, %xmm11
	addsd	%xmm12, %xmm11
	movsd	%xmm8, %xmm12
	addsd	%.Lceps, %xmm12
	movsd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13
	movsd	%.Lc1, %xmm12
	addsd	%xmm13, %xmm12
	movsd	%xmm10, %xmm13
	mulsd	%.Lc01, %xmm13
	movsd	%xmm11, %xmm14
	mulsd	%.Lc06, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%.Lc03, %xmm15
	movsd	%xmm13, %xmm10
	addsd	%xmm14, %xmm10
	addsd	%xmm15, %xmm10
	divsd	%xmm10, %xmm13
	divsd	%xmm10, %xmm14
	divsd	%xmm10, %xmm15
	movsd	%xmm1, %xmm10
	mulsd	%.Lc2, %xmm10
	movsd	%xmm2, %xmm11
	mulsd	%.Lc7, %xmm11
	subsd	%xmm11, %xmm10
	movsd	%xmm3, %xmm11
	mulsd	%.Lc11, %xmm11
	addsd	%xmm11, %xmm10
	mulsd	%.Lcinv6, %xmm10
	movsd	%xmm2, %xmm11
	movq	%xmm11, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%.Lc5, %xmm12
	addsd	%xmm12, %xmm11
	movsd	%xmm4, %xmm12
	mulsd	%.Lc2, %xmm12
	addsd	%xmm12, %xmm11
	mulsd	%.Lcinv6, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%.Lc2, %xmm12
	movsd	%xmm4, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm5, %xmm13
	movq	%xmm13, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12
	movsd	%xmm10, %xmm13
	mulsd	%xmm13, %xmm13
	movsd	%xmm11, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm14, %xmm13
	addsd	%xmm15, %xmm13
	movsd	%xmm10, %xmm14
	mulsd	%.Lc03, %xmm14
	movsd	%xmm11, %xmm15
	mulsd	%.Lc06, %xmm15
	movsd	%xmm12, %xmm10
	mulsd	%.Lc01, %xmm10
	movsd	%xmm14, %xmm11
	addsd	%xmm15, %xmm11
	addsd	%xmm10, %xmm11
	divsd	%xmm11, %xmm14
	divsd	%xmm11, %xmm15
	divsd	%xmm11, %xmm10
	movsd	%xmm1, %xmm12
	movq	%xmm12, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm12
	movsd	%xmm2, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%.Lc2, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12
	movsd	%xmm2, %xmm13
	mulsd	%.Lc2, %xmm13
	movsd	%xmm3, %xmm14
	mulsd	%.Lc5, %xmm14
	addsd	%xmm14, %xmm13
	movsd	%xmm4, %xmm14
	movq	%xmm14, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm14
	addsd	%xmm14, %xmm13
	mulsd	%.Lcinv6, %xmm13
	movsd	%xmm3, %xmm14
	mulsd	%.Lc11, %xmm14
	movsd	%xmm4, %xmm15
	mulsd	%.Lc7, %xmm15
	subsd	%xmm15, %xmm14
	movsd	%xmm5, %xmm15
	mulsd	%.Lc2, %xmm15
	addsd	%xmm15, %xmm14
	mulsd	%.Lcinv6, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%xmm14, %xmm15
	movsd	%xmm13, %xmm10
	mulsd	%xmm15, %xmm10
	addsd	%xmm10, %xmm15
	movsd	%xmm14, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm15
	movsd	%xmm13, %xmm10
	mulsd	%xmm0, %xmm10
	movsd	%.Lc1, %xmm11
	subsd	%xmm0, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%xmm11, %xmm12
	addsd	%xmm12, %xmm10
	movsd	%xmm15, %xmm11
	mulsd	%xmm0, %xmm11
	movsd	%.Lc1, %xmm12
	subsd	%xmm0, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%xmm12, %xmm13
	addsd	%xmm13, %xmm11
	movsd	%xmm10, %xmm12
	subsd	%xmm3, %xmm12
	movsd	%xmm3, %xmm13
	subsd	%xmm11, %xmm13
	mulsd	%xmm13, %xmm12
	comisd	%.Lc0, %xmm12
	jle	.Lboth_s2_v4
	movsd	%xmm10, %xmm13
	movsd	%xmm11, %xmm14
	jmp	.Lstore_v4
.Lboth_s2_v4:
	movsd	%xmm3, %xmm13
	movsd	%xmm3, %xmm14
.Lstore_v4:
	movsd	%xmm14, 32(%r12)
	movsd	%xmm13, 32(%r13)

	# v=5
	movsd	5(%r14), %xmm1
	movsd	13(%r14), %xmm2
	movsd	21(%r14), %xmm3
	movsd	29(%r14), %xmm4
	movsd	37(%r14), %xmm5
	movsd	%xmm2, %xmm6
	mulsd	%.Lc2, %xmm6
	movsd	%xmm1, %xmm7
	subsd	%xmm6, %xmm7
	addsd	%xmm3, %xmm7
	movsd	%xmm7, %xmm6
	mulsd	%xmm7, %xmm6
	mulsd	%.Lc1312, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	%.Lc4, %xmm7
	movsd	%xmm1, %xmm8
	subsd	%xmm7, %xmm8
	movsd	%xmm3, %xmm7
	mulsd	%.Lc3, %xmm7
	addsd	%xmm7, %xmm8
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc025, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	%.Lc2, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm7, %xmm8
	addsd	%xmm4, %xmm8
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc1312, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm4, %xmm8
	movsd	%xmm8, %xmm9
	mulsd	%xmm8, %xmm9
	mulsd	%.Lc025, %xmm9
	addsd	%xmm9, %xmm7
	movsd	%xmm4, %xmm8
	mulsd	%.Lc2, %xmm8
	movsd	%xmm3, %xmm9
	subsd	%xmm8, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, %xmm8
	mulsd	%xmm9, %xmm8
	mulsd	%.Lc1312, %xmm8
	movsd	%xmm3, %xmm9
	mulsd	%.Lc3, %xmm9
	movsd	%xmm4, %xmm10
	mulsd	%.Lc4, %xmm10
	subsd	%xmm10, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, %xmm10
	mulsd	%xmm9, %xmm10
	mulsd	%.Lc025, %xmm10
	addsd	%xmm10, %xmm8
	movsd	%xmm6, %xmm9
	subsd	%xmm8, %xmm9
	movq	%xmm9, %rax
	andq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm9
	movsd	%xmm6, %xmm10
	addsd	%.Lceps, %xmm10
	movsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%.Lc1, %xmm10
	addsd	%xmm11, %xmm10
	movsd	%xmm7, %xmm11
	addsd	%.Lceps, %xmm11
	movsd	%xmm9, %xmm12
	divsd	%xmm11, %xmm12
	movsd	%.Lc1, %xmm11
	addsd	%xmm12, %xmm11
	movsd	%xmm8, %xmm12
	addsd	%.Lceps, %xmm12
	movsd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13
	movsd	%.Lc1, %xmm12
	addsd	%xmm13, %xmm12
	movsd	%xmm10, %xmm13
	mulsd	%.Lc01, %xmm13
	movsd	%xmm11, %xmm14
	mulsd	%.Lc06, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%.Lc03, %xmm15
	movsd	%xmm13, %xmm10
	addsd	%xmm14, %xmm10
	addsd	%xmm15, %xmm10
	divsd	%xmm10, %xmm13
	divsd	%xmm10, %xmm14
	divsd	%xmm10, %xmm15
	movsd	%xmm1, %xmm10
	mulsd	%.Lc2, %xmm10
	movsd	%xmm2, %xmm11
	mulsd	%.Lc7, %xmm11
	subsd	%xmm11, %xmm10
	movsd	%xmm3, %xmm11
	mulsd	%.Lc11, %xmm11
	addsd	%xmm11, %xmm10
	mulsd	%.Lcinv6, %xmm10
	movsd	%xmm2, %xmm11
	movq	%xmm11, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%.Lc5, %xmm12
	addsd	%xmm12, %xmm11
	movsd	%xmm4, %xmm12
	mulsd	%.Lc2, %xmm12
	addsd	%xmm12, %xmm11
	mulsd	%.Lcinv6, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%.Lc2, %xmm12
	movsd	%xmm4, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm5, %xmm13
	movq	%xmm13, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12
	movsd	%xmm10, %xmm13
	mulsd	%xmm13, %xmm13
	movsd	%xmm11, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm14, %xmm13
	addsd	%xmm15, %xmm13
	movsd	%xmm10, %xmm14
	mulsd	%.Lc03, %xmm14
	movsd	%xmm11, %xmm15
	mulsd	%.Lc06, %xmm15
	movsd	%xmm12, %xmm10
	mulsd	%.Lc01, %xmm10
	movsd	%xmm14, %xmm11
	addsd	%xmm15, %xmm11
	addsd	%xmm10, %xmm11
	divsd	%xmm11, %xmm14
	divsd	%xmm11, %xmm15
	divsd	%xmm11, %xmm10
	movsd	%xmm1, %xmm12
	movq	%xmm12, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm12
	movsd	%xmm2, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%.Lc2, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12
	movsd	%xmm2, %xmm13
	mulsd	%.Lc2, %xmm13
	movsd	%xmm3, %xmm14
	mulsd	%.Lc5, %xmm14
	addsd	%xmm14, %xmm13
	movsd	%xmm4, %xmm14
	movq	%xmm14, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm14
	addsd	%xmm14, %xmm13
	mulsd	%.Lcinv6, %xmm13
	movsd	%xmm3, %xmm14
	mulsd	%.Lc11, %xmm14
	movsd	%xmm4, %xmm15
	mulsd	%.Lc7, %xmm15
	subsd	%xmm15, %xmm14
	movsd	%xmm5, %xmm15
	mulsd	%.Lc2, %xmm15
	addsd	%xmm15, %xmm14
	mulsd	%.Lcinv6, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%xmm14, %xmm15
	movsd	%xmm13, %xmm10
	mulsd	%xmm15, %xmm10
	addsd	%xmm10, %xmm15
	movsd	%xmm14, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm15
	movsd	%xmm13, %xmm10
	mulsd	%xmm0, %xmm10
	movsd	%.Lc1, %xmm11
	subsd	%xmm0, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%xmm11, %xmm12
	addsd	%xmm12, %xmm10
	movsd	%xmm15, %xmm11
	mulsd	%xmm0, %xmm11
	movsd	%.Lc1, %xmm12
	subsd	%xmm0, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%xmm12, %xmm13
	addsd	%xmm13, %xmm11
	movsd	%xmm10, %xmm12
	subsd	%xmm3, %xmm12
	movsd	%xmm3, %xmm13
	subsd	%xmm11, %xmm13
	mulsd	%xmm13, %xmm12
	comisd	%.Lc0, %xmm12
	jle	.Lboth_s2_v5
	movsd	%xmm10, %xmm13
	movsd	%xmm11, %xmm14
	jmp	.Lstore_v5
.Lboth_s2_v5:
	movsd	%xmm3, %xmm13
	movsd	%xmm3, %xmm14
.Lstore_v5:
	movsd	%xmm14, 40(%r12)
	movsd	%xmm13, 40(%r13)

	# v=6
	movsd	6(%r14), %xmm1
	movsd	14(%r14), %xmm2
	movsd	22(%r14), %xmm3
	movsd	30(%r14), %xmm4
	movsd	38(%r14), %xmm5
	movsd	%xmm2, %xmm6
	mulsd	%.Lc2, %xmm6
	movsd	%xmm1, %xmm7
	subsd	%xmm6, %xmm7
	addsd	%xmm3, %xmm7
	movsd	%xmm7, %xmm6
	mulsd	%xmm7, %xmm6
	mulsd	%.Lc1312, %xmm6
	movsd	%xmm2, %xmm7
	mulsd	%.Lc4, %xmm7
	movsd	%xmm1, %xmm8
	subsd	%xmm7, %xmm8
	movsd	%xmm3, %xmm7
	mulsd	%.Lc3, %xmm7
	addsd	%xmm7, %xmm8
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc025, %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm3, %xmm7
	mulsd	%.Lc2, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm7, %xmm8
	addsd	%xmm4, %xmm8
	movsd	%xmm8, %xmm7
	mulsd	%xmm8, %xmm7
	mulsd	%.Lc1312, %xmm7
	movsd	%xmm2, %xmm8
	subsd	%xmm4, %xmm8
	movsd	%xmm8, %xmm9
	mulsd	%xmm8, %xmm9
	mulsd	%.Lc025, %xmm9
	addsd	%xmm9, %xmm7
	movsd	%xmm4, %xmm8
	mulsd	%.Lc2, %xmm8
	movsd	%xmm3, %xmm9
	subsd	%xmm8, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, %xmm8
	mulsd	%xmm9, %xmm8
	mulsd	%.Lc1312, %xmm8
	movsd	%xmm3, %xmm9
	mulsd	%.Lc3, %xmm9
	movsd	%xmm4, %xmm10
	mulsd	%.Lc4, %xmm10
	subsd	%xmm10, %xmm9
	addsd	%xmm5, %xmm9
	movsd	%xmm9, %xmm10
	mulsd	%xmm9, %xmm10
	mulsd	%.Lc025, %xmm10
	addsd	%xmm10, %xmm8
	movsd	%xmm6, %xmm9
	subsd	%xmm8, %xmm9
	movq	%xmm9, %rax
	andq	$0x7FFFFFFFFFFFFFFF, %rax
	movq	%rax, %xmm9
	movsd	%xmm6, %xmm10
	addsd	%.Lceps, %xmm10
	movsd	%xmm9, %xmm11
	divsd	%xmm10, %xmm11
	movsd	%.Lc1, %xmm10
	addsd	%xmm11, %xmm10
	movsd	%xmm7, %xmm11
	addsd	%.Lceps, %xmm11
	movsd	%xmm9, %xmm12
	divsd	%xmm11, %xmm12
	movsd	%.Lc1, %xmm11
	addsd	%xmm12, %xmm11
	movsd	%xmm8, %xmm12
	addsd	%.Lceps, %xmm12
	movsd	%xmm9, %xmm13
	divsd	%xmm12, %xmm13
	movsd	%.Lc1, %xmm12
	addsd	%xmm13, %xmm12
	movsd	%xmm10, %xmm13
	mulsd	%.Lc01, %xmm13
	movsd	%xmm11, %xmm14
	mulsd	%.Lc06, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%.Lc03, %xmm15
	movsd	%xmm13, %xmm10
	addsd	%xmm14, %xmm10
	addsd	%xmm15, %xmm10
	divsd	%xmm10, %xmm13
	divsd	%xmm10, %xmm14
	divsd	%xmm10, %xmm15
	movsd	%xmm1, %xmm10
	mulsd	%.Lc2, %xmm10
	movsd	%xmm2, %xmm11
	mulsd	%.Lc7, %xmm11
	subsd	%xmm11, %xmm10
	movsd	%xmm3, %xmm11
	mulsd	%.Lc11, %xmm11
	addsd	%xmm11, %xmm10
	mulsd	%.Lcinv6, %xmm10
	movsd	%xmm2, %xmm11
	movq	%xmm11, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%.Lc5, %xmm12
	addsd	%xmm12, %xmm11
	movsd	%xmm4, %xmm12
	mulsd	%.Lc2, %xmm12
	addsd	%xmm12, %xmm11
	mulsd	%.Lcinv6, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%.Lc2, %xmm12
	movsd	%xmm4, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm5, %xmm13
	movq	%xmm13, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12
	movsd	%xmm10, %xmm13
	mulsd	%xmm13, %xmm13
	movsd	%xmm11, %xmm14
	mulsd	%xmm14, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%xmm15, %xmm15
	addsd	%xmm14, %xmm13
	addsd	%xmm15, %xmm13
	movsd	%xmm10, %xmm14
	mulsd	%.Lc03, %xmm14
	movsd	%xmm11, %xmm15
	mulsd	%.Lc06, %xmm15
	movsd	%xmm12, %xmm10
	mulsd	%.Lc01, %xmm10
	movsd	%xmm14, %xmm11
	addsd	%xmm15, %xmm11
	addsd	%xmm10, %xmm11
	divsd	%xmm11, %xmm14
	divsd	%xmm11, %xmm15
	divsd	%xmm11, %xmm10
	movsd	%xmm1, %xmm12
	movq	%xmm12, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm12
	movsd	%xmm2, %xmm13
	mulsd	%.Lc5, %xmm13
	addsd	%xmm13, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%.Lc2, %xmm13
	addsd	%xmm13, %xmm12
	mulsd	%.Lcinv6, %xmm12
	movsd	%xmm2, %xmm13
	mulsd	%.Lc2, %xmm13
	movsd	%xmm3, %xmm14
	mulsd	%.Lc5, %xmm14
	addsd	%xmm14, %xmm13
	movsd	%xmm4, %xmm14
	movq	%xmm14, %rax
	orq	$0x8000000000000000, %rax
	movq	%rax, %xmm14
	addsd	%xmm14, %xmm13
	mulsd	%.Lcinv6, %xmm13
	movsd	%xmm3, %xmm14
	mulsd	%.Lc11, %xmm14
	movsd	%xmm4, %xmm15
	mulsd	%.Lc7, %xmm15
	subsd	%xmm15, %xmm14
	movsd	%xmm5, %xmm15
	mulsd	%.Lc2, %xmm15
	addsd	%xmm15, %xmm14
	mulsd	%.Lcinv6, %xmm14
	movsd	%xmm12, %xmm15
	mulsd	%xmm14, %xmm15
	movsd	%xmm13, %xmm10
	mulsd	%xmm15, %xmm10
	addsd	%xmm10, %xmm15
	movsd	%xmm14, %xmm10
	mulsd	%xmm10, %xmm10
	addsd	%xmm10, %xmm15
	movsd	%xmm13, %xmm10
	mulsd	%xmm0, %xmm10
	movsd	%.Lc1, %xmm11
	subsd	%xmm0, %xmm11
	movsd	%xmm3, %xmm12
	mulsd	%xmm11, %xmm12
	addsd	%xmm12, %xmm10
	movsd	%xmm15, %xmm11
	mulsd	%xmm0, %xmm11
	movsd	%.Lc1, %xmm12
	subsd	%xmm0, %xmm12
	movsd	%xmm3, %xmm13
	mulsd	%xmm12, %xmm13
	addsd	%xmm13, %xmm11
	movsd	%xmm10, %xmm12
	subsd	%xmm3, %xmm12
	movsd	%xmm3, %xmm13
	subsd	%xmm11, %xmm13
	mulsd	%xmm13, %xmm12
	comisd	%.Lc0, %xmm12
	jle	.Lboth_s2_v6
	movsd	%xmm10, %xmm13
	movsd	%xmm11, %xmm14
	jmp	.Lstore_v6
.Lboth_s2_v6:
	movsd	%xmm3, %xmm13
	movsd	%xmm3, %xmm14
.Lstore_v6:
	movsd	%xmm14, 48(%r12)
	movsd	%xmm13, 48(%r13)

	incq	%r10
	jmp	.Lloop_start

.Ldone:
	# Apply floor to density (v=0) and pressure (v=4)
	movsd	%rcx, %xmm0	# smalldens
	movsd	%r8, %xmm1	# smallpres
	movq	$0, %r10
.Lfloor_loop:
	cmpq	%r11, %r10
	jge	.Lfloor_done
	movq	%r9, %r12
	movq	%r10, %rax
	imulq	$7, %rax
	shlq	$3, %rax
	addq	%r12, %rax		# qm + 7*i*8
	movsd	(%rax), %xmm2
	comisd	%xmm0, %xmm2
	jge	.Lno_fd_qm
	movsd	%xmm0, (%rax)
.Lno_fd_qm:
	leaq	32(%rax), %rax
	movsd	(%rax), %xmm2
	comisd	%xmm1, %xmm2
	jge	.Lno_fp_qm
	movsd	%xmm1, (%rax)
.Lno_fp_qm:
	movq	%rbx, %r12
	movq	%r10, %rax
	imulq	$7, %rax
	shlq	$3, %rax
	addq	%r12, %rax		# qp + 7*i*8
	movsd	(%rax), %xmm2
	comisd	%xmm0, %xmm2
	jge	.Lno_fd_qp
	movsd	%xmm0, (%rax)
.Lno_fd_qp:
	leaq	32(%rax), %rax
	movsd	(%rax), %xmm2
	comisd	%xmm1, %xmm2
	jge	.Lno_fp_qp
	movsd	%xmm1, (%rax)
.Lno_fp_qp:
	incq	%r10
	jmp	.Lfloor_loop

.Lfloor_done:
	addq	$16, %rsp
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size spark_weno, .-spark_weno
	.ident "GCC: (Ubuntu) 11.4.0"
