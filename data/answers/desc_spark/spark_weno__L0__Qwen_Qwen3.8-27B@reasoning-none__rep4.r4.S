	.text
	.globl spark_weno
	.type spark_weno, @function

spark_weno:
	# void spark_weno(long n, const double *q, const double *flat,
	#                 double smalldens, double smallpres,
	#                 double *qm, double *qp)
	#
	# System V x86-64:
	#   %rdi = n
	#   %rsi = q
	#   %rdx = flat
	#   %xmm0 = smalldens
	#   %xmm1 = smallpres
	#   %rcx = qm
	#   %r8  = qp

	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	movq	%rsp, %rbp
	subq	$576, %rsp

	# Reserve stack space for temporary doubles
	# We'll use a frame of 576 bytes
	# Offsets from rbp:
	#   -8(%rbp):   n
	#   -16(%rbp):  q
	#   -24(%rbp):  flat
	#   -32(%rbp):  smalldens
	#   -40(%rbp):  smallpres
	#   -48(%rbp):  qm
	#   -56(%rbp):  qp
	#
	# Temp space starts at -64(%rbp), 512 bytes => -575(%rbp)

	movq	%rdi, %r12         # r12 = n
	movq	%rsi, %r13         # r13 = q
	movq	%rdx, %r14         # r14 = flat
	movq	%rcx, %r15         # r15 = qm
	movq	%r8, %rbx          # rbx = qp
	movsd	%xmm0, -32(%rbp)  # smalldens
	movsd	%xmm1, -40(%rbp)  # smallpres

	# Preload constants
	# 13.0/12.0 = 1.0833333333333333
	# 0.25
	# 1.0
	# 0.1
	# 0.6
	# 0.3
	# 1e-36
	# 2/6 = 1/3
	# 7/6
	# 11/6
	# 1/6
	# 5/6
	# -1.0
	# 0.0

	# 13/12 = 0x402A3D70A3D70A3D
	movq	$0x402A3D70A3D70A3D, -64(%rbp)
	# 0.25 = 0x3FC0000000000000
	movq	$0x3FC0000000000000, -72(%rbp)
	# 1.0 = 0x3FF0000000000000
	movq	$0x3FF0000000000000, -80(%rbp)
	# 0.1 = 0x3FB999999999999A
	movq	$0x3FB999999999999A, -88(%rbp)
	# 0.6 = 0x3FE3333333333333
	movq	$0x3FE3333333333333, -96(%rbp)
	# 0.3 = 0x3FD3333333333333
	movq	$0x3FD3333333333333, -104(%rbp)
	# 1e-36 = 0x31A1E01B2C38161E
	movq	$0x2C38161E, -112(%rbp)
	movl	$0x31A1E01B, -108(%rbp)
	# 1/3 = 0x3FC5555555555555
	movq	$0x3FC5555555555555, -120(%rbp)
	# 7/6 = 0x3FE199999999999A
	movq	$0x3FE199999999999A, -128(%rbp)
	# 11/6 = 0x3FE1333333333334
	movq	$0x3FE1333333333334, -136(%rbp)
	# 1/6 = 0x3FB5555555555555
	movq	$0x3FB5555555555555, -144(%rbp)
	# 5/6 = 0x3FD0AAAAAAAAAAAB
	movq	$0x3FD0AAAAAAAAAAAB, -152(%rbp)
	# -1.0 = 0xBFF0000000000000
	movq	$0xBFF0000000000000, -160(%rbp)
	# 0.0
	movq	$0, -168(%rbp)

	movq	$0, %rax            # i = 0

.Li_loop:
	cmpq	%rax, %r12
	jge	.Ldone

	# f = flat[i]
	movsd	(%r14, %rax, 8), %xmm0

	movq	$0, %rcx           # v = 0

.Lv_loop:
	cmpq	$7, %rcx
	jge	.Lv_done

	# Compute offset for Q(i-2, v)
	# Q(i-2, v) = q[7*((i-2)+2) + v] = q[7*i + v]
	# Q(i-1, v) = q[7*i + 7 + v]
	# Q(i, v)   = q[7*i + 14 + v]
	# Q(i+1, v) = q[7*i + 21 + v]
	# Q(i+2, v) = q[7*i + 28 + v]

	imulq	$7, %rax, %r11     # 7*i
	addq	%rcx, %r11          # 7*i + v

	# Load s0..s4
	movsd	(%r13, %r11, 1), %xmm1      # s0
	movsd	8(%r13, %r11, 1), %xmm2     # s1
	movsd	16(%r13, %r11, 1), %xmm3    # s2
	movsd	24(%r13, %r11, 1), %xmm4    # s3
	movsd	32(%r13, %r11, 1), %xmm5    # s4

	# Store s0..s4 on stack
	movsd	%xmm1, -176(%rbp)   # s0
	movsd	%xmm2, -184(%rbp)   # s1
	movsd	%xmm3, -192(%rbp)   # s2
	movsd	%xmm4, -200(%rbp)   # s3
	movsd	%xmm5, -208(%rbp)   # s4

	# --- Compute b1, b2, b3 ---

	# t1 = s0 - 2*s1 + s2
	movsd	-176(%rbp), %xmm6
	movsd	-184(%rbp), %xmm7
	addsd	%xmm7, %xmm7
	subsd	%xmm7, %xmm6
	addsd	-192(%rbp), %xmm6
	movsd	%xmm6, -216(%rbp)   # t1

	# u1 = s0 - 4*s1 + 3*s2
	movsd	-184(%rbp), %xmm7
	addsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm7        # 4*s1
	movsd	-192(%rbp), %xmm8
	addsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm8        # 3*s2
	movsd	-176(%rbp), %xmm6
	subsd	%xmm7, %xmm6
	addsd	%xmm8, %xmm6
	movsd	%xmm6, -224(%rbp)   # u1

	# b1 = (13/12)*t1^2 + 0.25*u1^2
	movsd	-216(%rbp), %xmm6
	mulsd	%xmm6, %xmm6
	movsd	-64(%rbp), %xmm7
	mulsd	%xmm7, %xmm6
	movsd	-224(%rbp), %xmm8
	mulsd	%xmm8, %xmm8
	movsd	-72(%rbp), %xmm9
	mulsd	%xmm9, %xmm8
	addsd	%xmm8, %xmm6
	movsd	%xmm6, -232(%rbp)   # b1

	# t2 = s1 - 2*s2 + s3
	movsd	-184(%rbp), %xmm6
	movsd	-192(%rbp), %xmm7
	addsd	%xmm7, %xmm7
	subsd	%xmm7, %xmm6
	addsd	-200(%rbp), %xmm6
	movsd	%xmm6, -240(%rbp)   # t2

	# u2 = s1 - s3
	movsd	-184(%rbp), %xmm6
	subsd	-200(%rbp), %xmm6
	movsd	%xmm6, -248(%rbp)   # u2

	# b2 = (13/12)*t2^2 + 0.25*u2^2
	movsd	-240(%rbp), %xmm6
	mulsd	%xmm6, %xmm6
	movsd	-64(%rbp), %xmm7
	mulsd	%xmm7, %xmm6
	movsd	-248(%rbp), %xmm8
	mulsd	%xmm8, %xmm8
	movsd	-72(%rbp), %xmm9
	mulsd	%xmm9, %xmm8
	addsd	%xmm8, %xmm6
	movsd	%xmm6, -256(%rbp)   # b2

	# t3 = s2 - 2*s3 + s4
	movsd	-192(%rbp), %xmm6
	movsd	-200(%rbp), %xmm7
	addsd	%xmm7, %xmm7
	subsd	%xmm7, %xmm6
	addsd	-208(%rbp), %xmm6
	movsd	%xmm6, -264(%rbp)   # t3

	# u3 = 3*s2 - 4*s3 + s4
	movsd	-200(%rbp), %xmm7
	addsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm7        # 4*s3
	movsd	-192(%rbp), %xmm8
	addsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm8        # 3*s2
	subsd	%xmm7, %xmm8
	addsd	-208(%rbp), %xmm8
	movsd	%xmm8, -272(%rbp)   # u3

	# b3 = (13/12)*t3^2 + 0.25*u3^2
	movsd	-264(%rbp), %xmm6
	mulsd	%xmm6, %xmm6
	movsd	-64(%rbp), %xmm7
	mulsd	%xmm7, %xmm6
	movsd	-272(%rbp), %xmm8
	mulsd	%xmm8, %xmm8
	movsd	-72(%rbp), %xmm9
	mulsd	%xmm9, %xmm8
	addsd	%xmm8, %xmm6
	movsd	%xmm6, -280(%rbp)   # b3

	# tau = |b1 - b3|
	movsd	-232(%rbp), %xmm6
	subsd	-280(%rbp), %xmm6
	# abs
	movl	$0x7FFFFFFFFFFFFFFF, %eax
	movq	%rax, -288(%rbp)
	movsd	-288(%rbp), %xmm7
	andpd	%xmm7, %xmm6
	movsd	%xmm6, -296(%rbp)   # tau

	# b1_new = 1 + tau/(b1 + 1e-36)
	movsd	-232(%rbp), %xmm6
	movsd	-112(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	-296(%rbp), %xmm8
	divsd	%xmm6, %xmm8
	movsd	-80(%rbp), %xmm9
	addsd	%xmm8, %xmm9
	movsd	%xmm9, -304(%rbp)   # b1_new

	# b2_new = 1 + tau/(b2 + 1e-36)
	movsd	-256(%rbp), %xmm6
	movsd	-112(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	-296(%rbp), %xmm8
	divsd	%xmm6, %xmm8
	movsd	-80(%rbp), %xmm9
	addsd	%xmm8, %xmm9
	movsd	%xmm9, -312(%rbp)   # b2_new

	# b3_new = 1 + tau/(b3 + 1e-36)
	movsd	-280(%rbp), %xmm6
	movsd	-112(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	-296(%rbp), %xmm8
	divsd	%xmm6, %xmm8
	movsd	-80(%rbp), %xmm9
	addsd	%xmm8, %xmm9
	movsd	%xmm9, -320(%rbp)   # b3_new

	# --- Compute up ---
	# a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3
	movsd	-304(%rbp), %xmm6
	movsd	-88(%rbp), %xmm7
	mulsd	%xmm7, %xmm6        # a1
	movsd	-312(%rbp), %xmm8
	movsd	-96(%rbp), %xmm9
	mulsd	%xmm9, %xmm8        # a2
	movsd	-320(%rbp), %xmm10
	movsd	-104(%rbp), %xmm11
	mulsd	%xmm11, %xmm10      # a3

	movsd	%xmm6, -328(%rbp)   # a1
	movsd	%xmm8, -336(%rbp)   # a2
	movsd	%xmm10, -344(%rbp)  # a3

	# inv = 1/(a1+a2+a3)
	movsd	-328(%rbp), %xmm12
	addsd	-336(%rbp), %xmm12
	addsd	-344(%rbp), %xmm12
	movsd	-80(%rbp), %xmm13
	divsd	%xmm12, %xmm13
	movsd	%xmm13, -352(%rbp)  # inv

	# up_raw = inv*(a1*(2/6*s0 - 7/6*s1 + 11/6*s2)
	#             + a2*(-1/6*s1 + 5/6*s2 + 2/6*s3)
	#             + a3*(2/6*s2 + 5/6*s3 - 1/6*s4))

	# Term1 = a1*(2/6*s0 - 7/6*s1 + 11/6*s2)
	movsd	-120(%rbp), %xmm6
	mulsd	-176(%rbp), %xmm6
	movsd	-128(%rbp), %xmm7
	mulsd	-184(%rbp), %xmm7
	subsd	%xmm7, %xmm6
	movsd	-136(%rbp), %xmm7
	mulsd	-192(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	mulsd	-328(%rbp), %xmm6
	movsd	%xmm6, -360(%rbp)

	# Term2 = a2*(-1/6*s1 + 5/6*s2 + 2/6*s3)
	movsd	-144(%rbp), %xmm6
	mulsd	-184(%rbp), %xmm6
	mulsd	-160(%rbp), %xmm6
	movsd	-152(%rbp), %xmm7
	mulsd	-192(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	-120(%rbp), %xmm7
	mulsd	-200(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	mulsd	-336(%rbp), %xmm6
	movsd	%xmm6, -368(%rbp)

	# Term3 = a3*(2/6*s2 + 5/6*s3 - 1/6*s4)
	movsd	-120(%rbp), %xmm6
	mulsd	-192(%rbp), %xmm6
	movsd	-152(%rbp), %xmm7
	mulsd	-200(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	-144(%rbp), %xmm7
	mulsd	-208(%rbp), %xmm7
	subsd	%xmm7, %xmm6
	mulsd	-344(%rbp), %xmm6
	movsd	%xmm6, -376(%rbp)

	# up_raw = inv * (term1 + term2 + term3)
	movsd	-360(%rbp), %xmm6
	addsd	-368(%rbp), %xmm6
	addsd	-376(%rbp), %xmm6
	mulsd	-352(%rbp), %xmm6
	movsd	%xmm6, -384(%rbp)   # up_raw

	# up = f * up_raw + (1-f) * s2
	movsd	-384(%rbp), %xmm6
	mulsd	%xmm0, %xmm6        # f * up_raw
	movsd	-80(%rbp), %xmm7
	subsd	%xmm0, %xmm7
	mulsd	-192(%rbp), %xmm7   # (1-f)*s2
	addsd	%xmm7, %xmm6
	movsd	%xmm6, -392(%rbp)   # up

	# --- Compute um ---
	# a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3
	movsd	-304(%rbp), %xmm6
	movsd	-104(%rbp), %xmm7
	mulsd	%xmm7, %xmm6        # a1
	movsd	-312(%rbp), %xmm8
	movsd	-96(%rbp), %xmm9
	mulsd	%xmm9, %xmm8        # a2
	movsd	-320(%rbp), %xmm10
	movsd	-88(%rbp), %xmm11
	mulsd	%xmm11, %xmm10      # a3

	movsd	%xmm6, -400(%rbp)   # a1
	movsd	%xmm8, -408(%rbp)   # a2
	movsd	%xmm10, -416(%rbp)  # a3

	# inv = 1/(a1+a2+a3)
	movsd	-400(%rbp), %xmm12
	addsd	-408(%rbp), %xmm12
	addsd	-416(%rbp), %xmm12
	movsd	-80(%rbp), %xmm13
	divsd	%xmm12, %xmm13
	movsd	%xmm13, -424(%rbp)  # inv

	# um_raw = inv*(a1*(-1/6*s0 + 5/6*s1 + 2/6*s2)
	#             + a2*(2/6*s1 + 5/6*s2 - 1/6*s3)
	#             + a3*(11/6*s2 - 7/6*s3 + 2/6*s4))

	# Term1 = a1*(-1/6*s0 + 5/6*s1 + 2/6*s2)
	movsd	-144(%rbp), %xmm6
	mulsd	-176(%rbp), %xmm6
	mulsd	-160(%rbp), %xmm6
	movsd	-152(%rbp), %xmm7
	mulsd	-184(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	-120(%rbp), %xmm7
	mulsd	-192(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	mulsd	-400(%rbp), %xmm6
	movsd	%xmm6, -432(%rbp)

	# Term2 = a2*(2/6*s1 + 5/6*s2 - 1/6*s3)
	movsd	-120(%rbp), %xmm6
	mulsd	-184(%rbp), %xmm6
	movsd	-152(%rbp), %xmm7
	mulsd	-192(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	-144(%rbp), %xmm7
	mulsd	-200(%rbp), %xmm7
	subsd	%xmm7, %xmm6
	mulsd	-408(%rbp), %xmm6
	movsd	%xmm6, -440(%rbp)

	# Term3 = a3*(11/6*s2 - 7/6*s3 + 2/6*s4)
	movsd	-136(%rbp), %xmm6
	mulsd	-192(%rbp), %xmm6
	movsd	-128(%rbp), %xmm7
	mulsd	-200(%rbp), %xmm7
	subsd	%xmm7, %xmm6
	movsd	-120(%rbp), %xmm7
	mulsd	-208(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	mulsd	-416(%rbp), %xmm6
	movsd	%xmm6, -448(%rbp)

	# um_raw = inv * (term1 + term2 + term3)
	movsd	-432(%rbp), %xmm6
	addsd	-440(%rbp), %xmm6
	addsd	-448(%rbp), %xmm6
	mulsd	-424(%rbp), %xmm6
	movsd	%xmm6, -456(%rbp)   # um_raw

	# um = f * um_raw + (1-f) * s2
	movsd	-456(%rbp), %xmm6
	mulsd	%xmm0, %xmm6
	movsd	-80(%rbp), %xmm7
	subsd	%xmm0, %xmm7
	mulsd	-192(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, -464(%rbp)   # um

	# Check: (up - s2)*(s2 - um) <= 0
	movsd	-392(%rbp), %xmm6
	subsd	-192(%rbp), %xmm6
	movsd	-192(%rbp), %xmm7
	subsd	-464(%rbp), %xmm7
	mulsd	%xmm7, %xmm6
	movsd	-168(%rbp), %xmm7
	ucomisd	%xmm7, %xmm6
	jnae	.Lno_clip

	movsd	-192(%rbp), %xmm6
	movsd	%xmm6, -392(%rbp)
	movsd	-192(%rbp), %xmm7
	movsd	%xmm7, -464(%rbp)

.Lno_clip:
	# Store up to qp[7*i+v] and um to qm[7*i+v]
	imulq	$7, %rax, %r11
	addq	%rcx, %r11

	movsd	-392(%rbp), %xmm6
	movsd	%xmm6, (%rbx, %r11, 1)
	movsd	-464(%rbp), %xmm6
	movsd	%xmm6, (%r15, %r11, 1)

	addq	$1, %rcx
	jmp	.Lv_loop

.Lv_done:
	# Apply density and pressure floors
	imulq	$7, %rax, %r11

	# qp[7*i + 0] (DENS)
	movsd	-32(%rbp), %xmm6
	movsd	(%rbx, %r11, 1), %xmm7
	ucomisd	%xmm6, %xmm7
	jnae	.Lskip_qp_dens
	movsd	%xmm6, (%rbx, %r11, 1)
.Lskip_qp_dens:

	# qp[7*i + 4] (PRES)
	movsd	-40(%rbp), %xmm6
	movsd	32(%rbx, %r11, 1), %xmm7
	ucomisd	%xmm6, %xmm7
	jnae	.Lskip_qp_pres
	movsd	%xmm6, 32(%rbx, %r11, 1)
.Lskip_qp_pres:

	# qm[7*i + 0] (DENS)
	movsd	-32(%rbp), %xmm6
	movsd	(%r15, %r11, 1), %xmm7
	ucomisd	%xmm6, %xmm7
	jnae	.Lskip_qm_dens
	movsd	%xmm6, (%r15, %r11, 1)
.Lskip_qm_dens:

	# qm[7*i + 4] (PRES)
	movsd	-40(%rbp), %xmm6
	movsd	32(%r15, %r11, 1), %xmm7
	ucomisd	%xmm6, %xmm7
	jnae	.Lskip_qm_pres
	movsd	%xmm6, 32(%r15, %r11, 1)
.Lskip_qm_pres:

	addq	$1, %rax
	jmp	.Li_loop

.Ldone:
	addq	$576, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	retq

	.size spark_weno, .-spark_weno
