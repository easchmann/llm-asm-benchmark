	.text
	.globl spark_weno
	.type spark_weno, @function
	.align 16

	# Constants for WENO
	.section .rodata
.LC_13_12:		.quad 0x3FF4444444444444	# 13/12
.LC_quarter:		.quad 0x3FC0000000000000	# 0.25
.LC_eps:		.quad 0x3202386A2EF50000	# 1e-36
.LC_1_0:		.quad 0x3FF0000000000000	# 1.0
.LC_0_1:		.quad 0x3F9999999999999A	# 0.1
.LC_0_3:		.quad 0x3F9CCCCCCCCCCCCD	# 0.3
.LC_0_6:		.quad 0x3FE3333333333333	# 0.6
.LC_2_0:		.quad 0x4000000000000000	# 2.0
.LC_3_0:		.quad 0x4008000000000000	# 3.0
.LC_4_0:		.quad 0x4010000000000000	# 4.0
.LC_5_0:		.quad 0x4014000000000000	# 5.0
.LC_6_0:		.quad 0x4018000000000000	# 6.0
.LC_7_0:		.quad 0x401C000000000000	# 7.0
.LC_11_0:		.quad 0x4026000000000000	# 11.0
.LC_neg1:		.quad 0xBFF0000000000000	# -1.0
.LC_neg7:		.quad 0xC01C000000000000	# -7.0
.LC_mask:		.quad 0x7FFFFFFFFFFFFFFF	# sign mask
	.text

spark_weno:
	push %rbp
	mov %rsp, %rbp
	push %rbx
	push %r12
	push %r13
	push %r14
	push %r15
	push %r8

	# Save parameters
	# %rdi = n, %rsi = q, %rdx = flat, %xmm0 = smalldens, %xmm1 = smallpres
	# %rcx = qm, %r8 = qp
	mov %rdi, %r13      # n
	mov %rsi, %r14      # q
	mov %rdx, %r15      # flat
	movsd %xmm0, %xmm13  # smalldens
	movsd %xmm1, %xmm14  # smallpres
	mov %rcx, %r12      # qm
	# r8 = qp, but we'll use it directly

	# Allocate stack space (200 bytes, rounded to 32)
	mov $200, %rax
	mov %rsp, %r10
	sub %rax, %rsp
	and $-32, %rsp

	# r10 = stack base for temporaries
	# We'll use:
	# 0-7:   s0
	# 8-15:  s1
	# 16-23: s2
	# 24-31: s3
	# 32-39: s4
	# 40-47: b1
	# 48-55: b2
	# 56-63: b3
	# 64-71: tau
	# 72-79: c1
	# 80-87: c2
	# 88-95: c3
	# 96-103:  wr1 (0.1*c1)
	# 104-111: wr2 (0.6*c2)
	# 112-119: wr3 (0.3*c3)
	# 120-127: wsum_r
	# 128-135: wr1_norm
	# 136-143: wr2_norm
	# 144-151: wr3_norm
	# 152-159: right1
	# 160-167: right2
	# 168-175: right3
	# 176-183: left1
	# 184-191: left2
	# 192-199: left3
	# 200-207: wl1 (0.3*c1)
	# 208-215: wl2 (0.6*c2)
	# 216-223: wl3 (0.1*c3)
	# 224-231: wsum_l
	# 232-239: wl1_norm
	# 240-247: wl2_norm
	# 248-255: wl3_norm
	# 256-263: right_face
	# 264-271: left_face

	test %r13, %r13
	jle .Ldone

	mov $0, %ecx

.Lcell_loop:
	# For cell i (in %ecx), compute base offsets for s0..s4
	# s0 = cell i-2 => q + 56*(i+0) = q + 56*i
	# s1 = cell i-1 => q + 56*(i+1) = q + 56*(i+1)
	# s2 = cell i   => q + 56*(i+2)
	# s3 = cell i+1 => q + 56*(i+3)
	# s4 = cell i+2 => q + 56*(i+4)

	mov %ecx, %eax
	imul $56, %eax, %r10   # r10 = 56*i
	# r10 = base for s0
	# r10 + 56 = base for s1
	# r10 + 112 = base for s2
	# r10 + 168 = base for s3
	# r10 + 224 = base for s4

	mov $0, %esi

.Lvar_loop:
	# esi = variable index (0-6)
	mov %esi, %eax
	imul $8, %eax, %r11   # r11 = 8*esi

	# Load s0, s1, s2, s3, s4
	movsd (%r14,%r10,%r11,1), %xmm0
	movsd 8(%r14,%r10,%r11,1), %xmm1
	movsd 16(%r14,%r10,%r11,1), %xmm2
	movsd 24(%r14,%r10,%r11,1), %xmm3
	movsd 32(%r14,%r10,%r11,1), %xmm4

	movsd %xmm0, (%rsp)
	movsd %xmm1, 8(%rsp)
	movsd %xmm2, 16(%rsp)
	movsd %xmm3, 24(%rsp)
	movsd %xmm4, 32(%rsp)

	# b1 = 13/12*(s0-2*s1+s2)^2 + 1/4*(s0-4*s1+3*s2)^2
	# t1 = s0 - 2*s1 + s2
	movsd (%rsp), %xmm5
	movsd 8(%rsp), %xmm6
	movsd .LC_2_0(%rip), %xmm7
	mulsd %xmm6, %xmm7
	subsd %xmm7, %xmm5
	movsd 16(%rsp), %xmm7
	addsd %xmm7, %xmm5
	mulsd %xmm5, %xmm5
	movsd .LC_13_12(%rip), %xmm6
	mulsd %xmm6, %xmm5

	# t2 = s0 - 4*s1 + 3*s2
	movsd (%rsp), %xmm7
	movsd 8(%rsp), %xmm0
	movsd .LC_4_0(%rip), %xmm1
	mulsd %xmm0, %xmm1
	subsd %xmm1, %xmm7
	movsd 16(%rsp), %xmm0
	movsd .LC_3_0(%rip), %xmm1
	mulsd %xmm0, %xmm1
	addsd %xmm1, %xmm7
	mulsd %xmm7, %xmm7
	movsd .LC_quarter(%rip), %xmm0
	mulsd %xmm0, %xmm7
	addsd %xmm7, %xmm5
	movsd %xmm5, 40(%rsp)   # b1

	# b2 = 13/12*(s1-2*s2+s3)^2 + 1/4*(s1-s3)^2
	movsd 8(%rsp), %xmm5
	movsd 16(%rsp), %xmm6
	movsd .LC_2_0(%rip), %xmm7
	mulsd %xmm6, %xmm7
	subsd %xmm7, %xmm5
	movsd 24(%rsp), %xmm7
	addsd %xmm7, %xmm5
	mulsd %xmm5, %xmm5
	movsd .LC_13_12(%rip), %xmm6
	mulsd %xmm6, %xmm5

	movsd 8(%rsp), %xmm7
	movsd 24(%rsp), %xmm0
	subsd %xmm0, %xmm7
	mulsd %xmm7, %xmm7
	movsd .LC_quarter(%rip), %xmm0
	mulsd %xmm0, %xmm7
	addsd %xmm7, %xmm5
	movsd %xmm5, 48(%rsp)   # b2

	# b3 = 13/12*(s2-2*s3+s4)^2 + 1/4*(3*s2-4*s3+s4)^2
	movsd 16(%rsp), %xmm5
	movsd 24(%rsp), %xmm6
	movsd .LC_2_0(%rip), %xmm7
	mulsd %xmm6, %xmm7
	subsd %xmm7, %xmm5
	movsd 32(%rsp), %xmm7
	addsd %xmm7, %xmm5
	mulsd %xmm5, %xmm5
	movsd .LC_13_12(%rip), %xmm6
	mulsd %xmm6, %xmm5

	movsd 16(%rsp), %xmm7
	movsd .LC_3_0(%rip), %xmm0
	mulsd %xmm7, %xmm0
	movsd 24(%rsp), %xmm7
	movsd .LC_4_0(%rip), %xmm1
	mulsd %xmm7, %xmm1
	subsd %xmm1, %xmm0
	movsd 32(%rsp), %xmm1
	addsd %xmm1, %xmm0
	mulsd %xmm0, %xmm0
	movsd .LC_quarter(%rip), %xmm1
	mulsd %xmm1, %xmm0
	addsd %xmm0, %xmm5
	movsd %xmm5, 56(%rsp)   # b3

	# tau = |b1 - b3|
	movsd 40(%rsp), %xmm0
	movsd 56(%rsp), %xmm1
	subsd %xmm1, %xmm0
	movd .LC_mask(%rip), %xmm1
	andpd %xmm1, %xmm0
	movsd %xmm0, 64(%rsp)   # tau

	# c1 = 1 + tau/(b1+eps)
	movsd 64(%rsp), %xmm0
	movsd 40(%rsp), %xmm1
	movsd .LC_eps(%rip), %xmm2
	addsd %xmm2, %xmm1
	divsd %xmm1, %xmm0
	movsd .LC_1_0(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 72(%rsp)   # c1

	# c2 = 1 + tau/(b2+eps)
	movsd 64(%rsp), %xmm0
	movsd 48(%rsp), %xmm1
	movsd .LC_eps(%rip), %xmm2
	addsd %xmm2, %xmm1
	divsd %xmm1, %xmm0
	movsd .LC_1_0(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 80(%rsp)   # c2

	# c3 = 1 + tau/(b3+eps)
	movsd 64(%rsp), %xmm0
	movsd 56(%rsp), %xmm1
	movsd .LC_eps(%rip), %xmm2
	addsd %xmm2, %xmm1
	divsd %xmm1, %xmm0
	movsd .LC_1_0(%rip), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 88(%rsp)   # c3

	# Right weights: 0.1*c1, 0.6*c2, 0.3*c3
	movsd 72(%rsp), %xmm0
	movsd .LC_0_1(%rip), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 96(%rsp)   # wr1

	movsd 80(%rsp), %xmm0
	movsd .LC_0_6(%rip), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 104(%rsp)  # wr2

	movsd 88(%rsp), %xmm0
	movsd .LC_0_3(%rip), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 112(%rsp)  # wr3

	movsd 96(%rsp), %xmm0
	movsd 104(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd 112(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 120(%rsp)  # wsum_r

	movsd 96(%rsp), %xmm0
	movsd 120(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 128(%rsp)  # wr1_norm

	movsd 104(%rsp), %xmm0
	movsd 120(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 136(%rsp)  # wr2_norm

	movsd 112(%rsp), %xmm0
	movsd 120(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 144(%rsp)  # wr3_norm

	# Right candidates
	# r1 = (2*s0 - 7*s1 + 11*s2)/6
	movsd (%rsp), %xmm0
	movsd .LC_2_0(%rip), %xmm1
	mulsd %xmm1, %xmm0
	movsd 8(%rsp), %xmm1
	movsd .LC_neg7(%rip), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 16(%rsp), %xmm1
	movsd .LC_11_0(%rip), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd .LC_6_0(%rip), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 152(%rsp)  # right1

	# r2 = (-s1 + 5*s2 + 2*s3)/6
	movsd 8(%rsp), %xmm0
	movsd .LC_neg1(%rip), %xmm1
	mulsd %xmm1, %xmm0
	movsd 16(%rsp), %xmm1
	movsd .LC_5_0(%rip), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%rsp), %xmm1
	movsd .LC_2_0(%rip), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd .LC_6_0(%rip), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 160(%rsp)  # right2

	# r3 = (2*s2 + 5*s3 - s4)/6
	movsd 16(%rsp), %xmm0
	movsd .LC_2_0(%rip), %xmm1
	mulsd %xmm1, %xmm0
	movsd 24(%rsp), %xmm1
	movsd .LC_5_0(%rip), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 32(%rsp), %xmm1
	movsd .LC_neg1(%rip), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd .LC_6_0(%rip), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 168(%rsp)  # right3

	# Left weights: 0.3*c1, 0.6*c2, 0.1*c3
	movsd 72(%rsp), %xmm0
	movsd .LC_0_3(%rip), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 200(%rsp)  # wl1

	movsd 80(%rsp), %xmm0
	movsd .LC_0_6(%rip), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 208(%rsp)  # wl2

	movsd 88(%rsp), %xmm0
	movsd .LC_0_1(%rip), %xmm1
	mulsd %xmm1, %xmm0
	movsd %xmm0, 216(%rsp)  # wl3

	movsd 200(%rsp), %xmm0
	movsd 208(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd 216(%rsp), %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 224(%rsp)  # wsum_l

	movsd 200(%rsp), %xmm0
	movsd 224(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 232(%rsp)  # wl1_norm

	movsd 208(%rsp), %xmm0
	movsd 224(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 240(%rsp)  # wl2_norm

	movsd 216(%rsp), %xmm0
	movsd 224(%rsp), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 248(%rsp)  # wl3_norm

	# Left candidates
	# l1 = (-s0 + 5*s1 + 2*s2)/6
	movsd (%rsp), %xmm0
	movsd .LC_neg1(%rip), %xmm1
	mulsd %xmm1, %xmm0
	movsd 8(%rsp), %xmm1
	movsd .LC_5_0(%rip), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 16(%rsp), %xmm1
	movsd .LC_2_0(%rip), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd .LC_6_0(%rip), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 176(%rsp)  # left1

	# l2 = (2*s1 + 5*s2 - s3)/6
	movsd 8(%rsp), %xmm0
	movsd .LC_2_0(%rip), %xmm1
	mulsd %xmm1, %xmm0
	movsd 16(%rsp), %xmm1
	movsd .LC_5_0(%rip), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 24(%rsp), %xmm1
	movsd .LC_neg1(%rip), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd .LC_6_0(%rip), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 184(%rsp)  # left2

	# l3 = (11*s2 - 7*s3 + 2*s4)/6
	movsd 16(%rsp), %xmm0
	movsd .LC_11_0(%rip), %xmm1
	mulsd %xmm1, %xmm0
	movsd 24(%rsp), %xmm1
	movsd .LC_neg7(%rip), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 32(%rsp), %xmm1
	movsd .LC_2_0(%rip), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd .LC_6_0(%rip), %xmm1
	divsd %xmm1, %xmm0
	movsd %xmm0, 192(%rsp)  # left3

	# Right face = wr1_norm*right1 + wr2_norm*right2 + wr3_norm*right3
	movsd 128(%rsp), %xmm0
	movsd 152(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 136(%rsp), %xmm1
	movsd 160(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 144(%rsp), %xmm1
	movsd 168(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 256(%rsp)  # right_face

	# Left face = wl1_norm*left1 + wl2_norm*left2 + wl3_norm*left3
	movsd 232(%rsp), %xmm0
	movsd 176(%rsp), %xmm1
	mulsd %xmm1, %xmm0
	movsd 240(%rsp), %xmm1
	movsd 184(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd 248(%rsp), %xmm1
	movsd 192(%rsp), %xmm2
	mulsd %xmm2, %xmm1
	addsd %xmm1, %xmm0
	movsd %xmm0, 264(%rsp)  # left_face

	# Mix with s2 using flat[i]
	mov %ecx, %eax
	imul $8, %eax, %r11
	movsd (%r15,%r11), %xmm0   # flat[i]

	# right_face = flat*right_face + (1-flat)*s2
	movsd 256(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	movsd .LC_1_0(%rip), %xmm2
	subsd %xmm0, %xmm2
	movsd 16(%rsp), %xmm3   # s2
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm1
	movsd %xmm1, 256(%rsp)

	# left_face = flat*left_face + (1-flat)*s2
	movsd 264(%rsp), %xmm1
	mulsd %xmm0, %xmm1
	movsd .LC_1_0(%rip), %xmm2
	subsd %xmm0, %xmm2
	movsd 16(%rsp), %xmm3
	mulsd %xmm3, %xmm2
	addsd %xmm2, %xmm1
	movsd %xmm1, 264(%rsp)

	# Check (right_face - s2) * (s2 - left_face) <= 0
	movsd 256(%rsp), %xmm0
	movsd 16(%rsp), %xmm1
	subsd %xmm1, %xmm0   # right_face - s2
	movsd 16(%rsp), %xmm1
	movsd 264(%rsp), %xmm2
	subsd %xmm2, %xmm1   # s2 - left_face
	mulsd %xmm1, %xmm0
	ucomisd $0.0, %xmm0
	jbe .Lset_both_s2
	jmp .Lstore_faces

.Lset_both_s2:
	movsd 16(%rsp), %xmm0
	movsd %xmm0, 256(%rsp)
	movsd %xmm0, 264(%rsp)

.Lstore_faces:
	# Store to qm[7*i + esi] and qp[7*i + esi]
	mov %ecx, %eax
	imul $56, %eax, %r10
	add %r11, %r10   # r10 = 56*i + 8*esi
	movsd 256(%rsp), %xmm0
	movsd %xmm0, (%r12,%r10)
	movsd 264(%rsp), %xmm0
	movsd %xmm0, (%r8,%r10)

	add $1, %esi
	cmp $7, %esi
	jl .Lvar_loop

	# Floor density and pressure for qm and qp
	mov %ecx, %eax
	imul $56, %eax, %r10

	# qm density
	movsd (%r12,%r10), %xmm0
	comisd %xmm13, %xmm0
	jbe .Lqm_d_ok
	movsd %xmm13, %xmm0
	movsd %xmm0, (%r12,%r10)
.Lqm_d_ok:
	# qm pressure (offset 32)
	lea 32(%r10), %r11
	movsd (%r12,%r11), %xmm0
	comisd %xmm14, %xmm0
	jbe .Lqm_p_ok
	movsd %xmm14, %xmm0
	movsd %xmm0, (%r12,%r11)
.Lqm_p_ok:
	# qp density
	movsd (%r8,%r10), %xmm0
	comisd %xmm13, %xmm0
	jbe .Lqp_d_ok
	movsd %xmm13, %xmm0
	movsd %xmm0, (%r8,%r10)
.Lqp_d_ok:
	# qp pressure
	movsd (%r8,%r11), %xmm0
	comisd %xmm14, %xmm0
	jbe .Lqp_p_ok
	movsd %xmm14, %xmm0
	movsd %xmm0, (%r8,%r11)
.Lqp_p_ok:

	inc %ecx
	cmp %r13, %ecx
	jl .Lcell_loop

.Ldone:
	# Restore
	mov %r10, %rsp
	and $-32, %rsp
	# Restore original rsp
	add $8, %rsp   # we did mov %rsp, %r10 after sub, so r10 = aligned rsp
	# Actually, let me restore properly
	# We saved r10 = original rsp before alignment
	# Let me redo the epilogue

	# Better epilogue:
	mov %rbp, %rsp
	pop %r8
	pop %r15
	pop %r14
	pop %r13
	pop %r12
	pop %rbx
	pop %rbp
	ret
	.size spark_weno, .-spark_weno
