	.text
	.globl spark_weno
	.type spark_weno, @function

	# void spark_weno(long n, const double *q, const double *flat,
	#                  double smalldens, double smallpres,
	#                  double *qm, double *qp)
	#
	# System V x86-64:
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

	# Save scalars we need across loops
	movq	%rdi, -8(%rbp)     # n
	movq	%rsi, -16(%rbp)    # q
	movq	%rdx, -24(%rbp)    # flat
	movsd	%xmm0, -32(%rbp)  # smalldens
	movsd	%xmm1, -40(%rbp)  # smallpres
	movq	%rcx, -48(%rbp)    # qm
	movq	%r8, -56(%rbp)     # qp

	# Preload constants
	# 13.0/12.0
	movl	$0x402A3D70A3D70A3D, %eax
	movq	%rax, -64(%rbp)
	# 0.25
	movl	$0x3FC999999999999A, %eax
	movq	%rax, -72(%rbp)
	# 1.0
	movl	$0x3FF0000000000000, %eax
	movq	%rax, -80(%rbp)
	# 0.1
	movl	$0x3FB999999999999A, %eax
	movq	%rax, -88(%rbp)
	# 0.6
	movl	$0x3FE3333333333333, %eax
	movq	%rax, -96(%rbp)
	# 0.3
	movl	$0x3FD3333333333333, %eax
	movq	%rax, -104(%rbp)
	# 1e-36: 0x2C38161E31A1E01B
	movl	$0x31A1E01B, %eax
	movl	$0x2C38161E, %edx
	movq	%rax, -112(%rbp)
	movl	%edx, -108(%rbp)
	# 2/6 = 1/3
	movl	$0x3FC5555555555555, %eax
	movq	%rax, -120(%rbp)
	# 7/6
	movl	$0x3FE199999999999A, %eax
	movq	%rax, -128(%rbp)
	# 11/6
	movl	$0x3FE1333333333334, %eax
	movq	%rax, -136(%rbp)
	# 1/6
	movl	$0x3FB5555555555555, %eax
	movq	%rax, -144(%rbp)
	# 5/6
	movl	$0x3FD0AAAAAAAAAAAB, %eax
	movq	%rax, -152(%rbp)

	movq	$0, %rax  # i

.Li_loop:
	cmpq	-8(%rbp), %rax
	jge	.Ldone

	# f = flat[i]
	movq	-24(%rbp), %r12
	movsd	(%r12, %rax, 8), %xmm0

	movq	$0, %rcx  # v

.Lv_loop:
	cmpq	$7, %rcx
	jge	.Lv_done

	# Compute offsets:
	# Q(i-2, v) = q[7*i + v]
	# Q(i-1, v) = q[7*i + 7 + v]
	# Q(i, v)   = q[7*i + 14 + v]
	# Q(i+1, v) = q[7*i + 21 + v]
	# Q(i+2, v) = q[7*i + 28 + v]

	movq	-16(%rbp), %rbx       # q
	imulq	$7, %rax, %r13       # 7*i
	addq	%rcx, %r13            # 7*i + v = offset for s0

	# Load s0..s4
	movsd	(%rbx, %r13, 1), %xmm1     # s0
	movsd	7(%rbx, %r13, 1), %xmm2    # s1
	movsd	14(%rbx, %r13, 1), %xmm3   # s2
	movsd	21(%rbx, %r13, 1), %xmm4   # s3
	movsd	28(%rbx, %r13, 1), %xmm5   # s4

	# Store s0..s4 on stack to preserve them
	# We'll use offsets -160..-184 (5 * 8 = 40 bytes)
	movsd	%xmm1, -160(%rbp)
	movsd	%xmm2, -168(%rbp)
	movsd	%xmm3, -176(%rbp)
	movsd	%xmm4, -184(%rbp)
	movsd	%xmm5, -192(%rbp)

	# t = s0 - 2*s1 + s2
	movsd	-160(%rbp), %xmm6   # s0
	movsd	-168(%rbp), %xmm7   # s1
	addsd	%xmm7, %xmm7         # 2*s1
	subsd	%xmm7, %xmm6         # s0 - 2*s1
	addsd	-176(%rbp), %xmm6    # + s2 => t

	# u = s0 - 4*s1 + 3*s2
	movsd	-168(%rbp), %xmm7   # s1
	addsd	%xmm7, %xmm7         # 2*s1
	addsd	%xmm7, %xmm7         # 4*s1
	movsd	-176(%rbp), %xmm8   # s2
	addsd	%xmm8, %xmm8         # 2*s2
	addsd	%xmm8, %xmm8         # 3*s2
	movsd	-160(%rbp), %xmm6   # s0
	subsd	%xmm7, %xmm6         # s0 - 4*s1
	addsd	%xmm8, %xmm6         # + 3*s2 => u

	# b1 = (13/12)*t^2 + 0.25*u^2
	movsd	%xmm6, %xmm9         # t
	mulsd	%xmm9, %xmm9         # t^2
	movsd	-64(%rbp), %xmm10    # 13/12
	mulsd	%xmm10, %xmm9        # (13/12)*t^2

	movsd	%xmm6, %xmm9         # u
	mulsd	%xmm9, %xmm9         # u^2
	movsd	-72(%rbp), %xmm10    # 0.25
	mulsd	%xmm10, %xmm9        # 0.25*u^2

	addsd	%xmm9, %xmm9         # wait, no: we need to add the two parts
	# Let me redo: we have (13/12)*t^2 in some reg, 0.25*u^2 in another
	# Let me be more careful

	# Redo b1:
	movsd	-160(%rbp), %xmm6   # s0
	movsd	-168(%rbp), %xmm7   # s1
	addsd	%xmm7, %xmm7
	subsd	%xmm7, %xmm6
	addsd	-176(%rbp), %xmm6   # t

	movsd	-168(%rbp), %xmm7   # s1
	addsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm7
	movsd	-176(%rbp), %xmm8
	addsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm8
	movsd	-160(%rbp), %xmm7
	subsd	%xmm7, %xmm7         # wait this is wrong, let me restart cleanly

	# I'll use a helper pattern. Let me just compute everything step by step with clear comments.

	# --- Compute b1, b2, b3 ---

	# t1 = s0 - 2*s1 + s2
	movsd	-160(%rbp), %xmm6
	movsd	-168(%rbp), %xmm7
	addsd	%xmm7, %xmm7
	subsd	%xmm7, %xmm6
	addsd	-176(%rbp), %xmm6
	movsd	%xmm6, -200(%rbp)   # save t1

	# u1 = s0 - 4*s1 + 3*s2
	movsd	-168(%rbp), %xmm7
	addsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm7         # 4*s1
	movsd	-176(%rbp), %xmm8
	addsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm8         # 3*s2
	movsd	-160(%rbp), %xmm6
	subsd	%xmm7, %xmm6
	addsd	%xmm8, %xmm6
	movsd	%xmm6, -208(%rbp)   # save u1

	# b1 = (13/12)*t1^2 + 0.25*u1^2
	movsd	-200(%rbp), %xmm6
	mulsd	%xmm6, %xmm6
	movsd	-64(%rbp), %xmm7
	mulsd	%xmm7, %xmm6

	movsd	-208(%rbp), %xmm7
	mulsd	%xmm7, %xmm7
	movsd	-72(%rbp), %xmm8
	mulsd	%xmm8, %xmm7

	addsd	%xmm7, %xmm6
	movsd	%xmm6, -216(%rbp)   # b1

	# t2 = s1 - 2*s2 + s3
	movsd	-168(%rbp), %xmm6
	movsd	-176(%rbp), %xmm7
	addsd	%xmm7, %xmm7
	subsd	%xmm7, %xmm6
	addsd	-184(%rbp), %xmm6
	movsd	%xmm6, -224(%rbp)   # t2

	# u2 = s1 - s3
	movsd	-168(%rbp), %xmm6
	subsd	-184(%rbp), %xmm6
	movsd	%xmm6, -232(%rbp)   # u2

	# b2 = (13/12)*t2^2 + 0.25*u2^2
	movsd	-224(%rbp), %xmm6
	mulsd	%xmm6, %xmm6
	movsd	-64(%rbp), %xmm7
	mulsd	%xmm7, %xmm6

	movsd	-232(%rbp), %xmm7
	mulsd	%xmm7, %xmm7
	movsd	-72(%rbp), %xmm8
	mulsd	%xmm8, %xmm7

	addsd	%xmm7, %xmm6
	movsd	%xmm6, -240(%rbp)   # b2

	# t3 = s2 - 2*s3 + s4
	movsd	-176(%rbp), %xmm6
	movsd	-184(%rbp), %xmm7
	addsd	%xmm7, %xmm7
	subsd	%xmm7, %xmm6
	addsd	-192(%rbp), %xmm6
	movsd	%xmm6, -248(%rbp)   # t3

	# u3 = 3*s2 - 4*s3 + s4
	movsd	-184(%rbp), %xmm7
	addsd	%xmm7, %xmm7
	addsd	%xmm7, %xmm7         # 4*s3
	movsd	-176(%rbp), %xmm8
	addsd	%xmm8, %xmm8
	addsd	%xmm8, %xmm8         # 3*s2
	subsd	%xmm7, %xmm8
	addsd	-192(%rbp), %xmm8
	movsd	%xmm8, -256(%rbp)   # u3

	# b3 = (13/12)*t3^2 + 0.25*u3^2
	movsd	-248(%rbp), %xmm6
	mulsd	%xmm6, %xmm6
	movsd	-64(%rbp), %xmm7
	mulsd	%xmm7, %xmm6

	movsd	-256(%rbp), %xmm7
	mulsd	%xmm7, %xmm7
	movsd	-72(%rbp), %xmm8
	mulsd	%xmm8, %xmm7

	addsd	%xmm7, %xmm6
	movsd	%xmm6, -264(%rbp)   # b3

	# tau = |b1 - b3|
	movsd	-216(%rbp), %xmm6
	subsd	-264(%rbp), %xmm6
	# abs: use andpd with sign mask
	movl	$0x7FFFFFFFFFFFFFFF, %eax
	movq	%rax, -272(%rbp)
	movsd	-272(%rbp), %xmm7
	andpd	%xmm7, %xmm6
	movsd	%xmm6, -280(%rbp)   # tau

	# b1 = 1 + tau/(b1 + 1e-36)
	movsd	-216(%rbp), %xmm6
	movsd	-112(%rbp), %xmm7   # 1e-36
	addsd	%xmm7, %xmm6
	movsd	-280(%rbp), %xmm8   # tau
	divsd	%xmm6, %xmm8
	movsd	-80(%rbp), %xmm9    # 1.0
	addsd	%xmm8, %xmm9
	movsd	%xmm9, -288(%rbp)   # new b1

	# b2 = 1 + tau/(b2 + 1e-36)
	movsd	-240(%rbp), %xmm6
	movsd	-112(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	-280(%rbp), %xmm8
	divsd	%xmm6, %xmm8
	movsd	-80(%rbp), %xmm9
	addsd	%xmm8, %xmm9
	movsd	%xmm9, -296(%rbp)   # new b2

	# b3 = 1 + tau/(b3 + 1e-36)
	movsd	-264(%rbp), %xmm6
	movsd	-112(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	-280(%rbp), %xmm8
	divsd	%xmm6, %xmm8
	movsd	-80(%rbp), %xmm9
	addsd	%xmm8, %xmm9
	movsd	%xmm9, -304(%rbp)   # new b3

	# --- Compute up ---
	# a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3
	movsd	-288(%rbp), %xmm6
	movsd	-88(%rbp), %xmm7
	mulsd	%xmm7, %xmm6         # a1
	movsd	-296(%rbp), %xmm8
	movsd	-96(%rbp), %xmm9
	mulsd	%xmm9, %xmm8         # a2
	movsd	-304(%rbp), %xmm10
	movsd	-104(%rbp), %xmm11
	mulsd	%xmm11, %xmm10       # a3

	# sum = a1+a2+a3
	movsd	%xmm6, %xmm12
	addsd	%xmm8, %xmm12
	addsd	%xmm10, %xmm12
	movsd	-80(%rbp), %xmm13
	divsd	%xmm12, %xmm13       # inv

	# up = inv*(a1*(2/6*s0 - 7/6*s1 + 11/6*s2)
	#         + a2*(-1/6*s1 + 5/6*s2 + 2/6*s3)
	#         + a3*(2/6*s2 + 5/6*s3 - 1/6*s4))

	# Term1 = a1 * (2/6*s0 - 7/6*s1 + 11/6*s2)
	movsd	-120(%rbp), %xmm6    # 2/6
	mulsd	-160(%rbp), %xmm6    # 2/6*s0
	movsd	-128(%rbp), %xmm7    # 7/6
	mulsd	-168(%rbp), %xmm7    # 7/6*s1
	subsd	%xmm7, %xmm6          # 2/6*s0 - 7/6*s1
	movsd	-136(%rbp), %xmm7    # 11/6
	mulsd	-176(%rbp), %xmm7    # 11/6*s2
	addsd	%xmm7, %xmm6
	mulsd	%xmm6, %xmm6         # wait, a1 is in %xmm6? No, let me reload
	# Let me redo more carefully

	# Store a1, a2, a3, inv for reuse
	movsd	%xmm6, -312(%rbp)    # a1
	movsd	%xmm8, -320(%rbp)    # a2
	movsd	%xmm10, -328(%rbp)   # a3
	movsd	%xmm13, -336(%rbp)   # inv

	# Term1 = a1*(2/6*s0 - 7/6*s1 + 11/6*s2)
	movsd	-120(%rbp), %xmm6
	mulsd	-160(%rbp), %xmm6
	movsd	-128(%rbp), %xmm7
	mulsd	-168(%rbp), %xmm7
	subsd	%xmm7, %xmm6
	movsd	-136(%rbp), %xmm7
	mulsd	-176(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	mulsd	-312(%rbp), %xmm6    # * a1
	movsd	%xmm6, -344(%rbp)

	# Term2 = a2*(-1/6*s1 + 5/6*s2 + 2/6*s3)
	movsd	-144(%rbp), %xmm6
	mulsd	-168(%rbp), %xmm6
	# negate: multiply by -1
	movl	$0xBFF0000000000000, %eax
	movq	%rax, -352(%rbp)
	movsd	-352(%rbp), %xmm7
	mulsd	%xmm7, %xmm6          # -1/6*s1
	movsd	-152(%rbp), %xmm7
	mulsd	-176(%rbp), %xmm7     # 5/6*s2
	addsd	%xmm7, %xmm6
	movsd	-120(%rbp), %xmm7
	mulsd	-184(%rbp), %xmm7     # 2/6*s3
	addsd	%xmm7, %xmm6
	mulsd	-320(%rbp), %xmm6     # * a2
	movsd	%xmm6, -360(%rbp)

	# Term3 = a3*(2/6*s2 + 5/6*s3 - 1/6*s4)
	movsd	-120(%rbp), %xmm6
	mulsd	-176(%rbp), %xmm6     # 2/6*s2
	movsd	-152(%rbp), %xmm7
	mulsd	-184(%rbp), %xmm7     # 5/6*s3
	addsd	%xmm7, %xmm6
	movsd	-144(%rbp), %xmm7
	mulsd	-192(%rbp), %xmm7     # 1/6*s4
	subsd	%xmm7, %xmm6           # - 1/6*s4
	mulsd	-328(%rbp), %xmm6     # * a3
	movsd	%xmm6, -368(%rbp)

	# up_raw = inv * (term1 + term2 + term3)
	movsd	-344(%rbp), %xmm6
	addsd	-360(%rbp), %xmm6
	addsd	-368(%rbp), %xmm6
	mulsd	-336(%rbp), %xmm6
	movsd	%xmm6, -376(%rbp)    # up_raw

	# up = f * up_raw + (1-f) * s2
	movsd	%xmm0, %xmm6          # f
	mulsd	-376(%rbp), %xmm6     # f * up_raw
	movsd	-80(%rbp), %xmm7
	subsd	%xmm0, %xmm7           # 1-f
	mulsd	-176(%rbp), %xmm7     # (1-f)*s2
	addsd	%xmm7, %xmm6
	movsd	%xmm6, -384(%rbp)    # up

	# --- Compute um ---
	# a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3
	movsd	-288(%rbp), %xmm6
	movsd	-104(%rbp), %xmm7
	mulsd	%xmm7, %xmm6          # a1
	movsd	-296(%rbp), %xmm8
	movsd	-96(%rbp), %xmm9
	mulsd	%xmm9, %xmm8          # a2
	movsd	-304(%rbp), %xmm10
	movsd	-88(%rbp), %xmm11
	mulsd	%xmm11, %xmm10        # a3

	movsd	%xmm6, %xmm12
	addsd	%xmm8, %xmm12
	addsd	%xmm10, %xmm12
	movsd	-80(%rbp), %xmm13
	divsd	%xmm12, %xmm13        # inv

	movsd	%xmm6, -392(%rbp)    # a1
	movsd	%xmm8, -400(%rbp)    # a2
	movsd	%xmm10, -408(%rbp)   # a3
	movsd	%xmm13, -416(%rbp)   # inv

	# um_raw = inv*(a1*(-1/6*s0 + 5/6*s1 + 2/6*s2)
	#             + a2*(2/6*s1 + 5/6*s2 - 1/6*s3)
	#             + a3*(11/6*s2 - 7/6*s3 + 2/6*s4))

	# Term1 = a1*(-1/6*s0 + 5/6*s1 + 2/6*s2)
	movsd	-144(%rbp), %xmm6
	mulsd	-160(%rbp), %xmm6
	mulsd	-352(%rbp), %xmm6     # * -1 => -1/6*s0
	movsd	-152(%rbp), %xmm7
	mulsd	-168(%rbp), %xmm7     # 5/6*s1
	addsd	%xmm7, %xmm6
	movsd	-120(%rbp), %xmm7
	mulsd	-176(%rbp), %xmm7     # 2/6*s2
	addsd	%xmm7, %xmm6
	mulsd	-392(%rbp), %xmm6     # * a1
	movsd	%xmm6, -424(%rbp)

	# Term2 = a2*(2/6*s1 + 5/6*s2 - 1/6*s3)
	movsd	-120(%rbp), %xmm6
	mulsd	-168(%rbp), %xmm6     # 2/6*s1
	movsd	-152(%rbp), %xmm7
	mulsd	-176(%rbp), %xmm7     # 5/6*s2
	addsd	%xmm7, %xmm6
	movsd	-144(%rbp), %xmm7
	mulsd	-184(%rbp), %xmm7     # 1/6*s3
	subsd	%xmm7, %xmm6
	mulsd	-400(%rbp), %xmm6     # * a2
	movsd	%xmm6, -432(%rbp)

	# Term3 = a3*(11/6*s2 - 7/6*s3 + 2/6*s4)
	movsd	-136(%rbp), %xmm6
	mulsd	-176(%rbp), %xmm6     # 11/6*s2
	movsd	-128(%rbp), %xmm7
	mulsd	-184(%rbp), %xmm7     # 7/6*s3
	subsd	%xmm7, %xmm6
	movsd	-120(%rbp), %xmm7
	mulsd	-192(%rbp), %xmm7     # 2/6*s4
	addsd	%xmm7, %xmm6
	mulsd	-408(%rbp), %xmm6     # * a3
	movsd	%xmm6, -440(%rbp)

	# um_raw = inv * (term1 + term2 + term3)
	movsd	-424(%rbp), %xmm6
	addsd	-432(%rbp), %xmm6
	addsd	-440(%rbp), %xmm6
	mulsd	-416(%rbp), %xmm6
	movsd	%xmm6, -448(%rbp)    # um_raw

	# um = f * um_raw + (1-f) * s2
	movsd	%xmm0, %xmm6
	mulsd	-448(%rbp), %xmm6
	movsd	-80(%rbp), %xmm7
	subsd	%xmm0, %xmm7
	mulsd	-176(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	%xmm6, -456(%rbp)    # um

	# Check: (up - s2)*(s2 - um) <= 0
	movsd	-384(%rbp), %xmm6     # up
	subsd	-176(%rbp), %xmm6     # up - s2
	movsd	-176(%rbp), %xmm7     # s2
	subsd	-456(%rbp), %xmm7     # s2 - um
	mulsd	%xmm7, %xmm6
	# compare with 0.0
	movsd	-80(%rbp), %xmm7      # use 1.0 as non-zero ref, but we need 0.0
	# Let me use a zero constant
	movl	$0x00000000, %eax
	movq	%rax, -464(%rbp)
	movsd	-464(%rbp), %xmm7
	ucomisd	%xmm7, %xmm6
	jnae	.Lno_clip
	# Condition true: up = s2, um = s2
	movsd	-176(%rbp), %xmm6
	movsd	%xmm6, -384(%rbp)
	movsd	-176(%rbp), %xmm7
	movsd	%xmm7, -456(%rbp)
.Lno_clip:

	# Store up and um to qp and qm
	movq	-56(%rbp), %r13       # qp
	movq	-48(%rbp), %r14       # qm
	imulq	$7, %rax, %r15       # 7*i
	addq	%rcx, %r15            # 7*i + v

	movsd	-384(%rbp), %xmm6
	movsd	(%r13, %r15, 1), %xmm7  # no, just store
	movsd	%xmm6, (%r13, %r15, 1)
	movsd	-456(%rbp), %xmm6
	movsd	%xmm6, (%r14, %r15, 1)

	addq	$1, %rcx
	jmp	.Lv_loop

.Lv_done:
	# Apply density and pressure floors
	movq	-56(%rbp), %r13       # qp
	movq	-48(%rbp), %r14       # qm
	imulq	$7, %rax, %r15       # 7*i

	# qp[7*i + DENS] (DENS=0)
	movsd	-32(%rbp), %xmm6     # smalldens
	movsd	(%r13, %r15, 1), %xmm7
	ucomisd	%xmm6, %xmm7
	jnae	.Lskip_qp_dens
	movsd	%xmm6, (%r13, %r15, 1)
.Lskip_qp_dens:

	# qp[7*i + PRES] (PRES=4, offset 32)
	movsd	-40(%rbp), %xmm6     # smallpres
	movsd	32(%r13, %r15, 1), %xmm7
	ucomisd	%xmm6, %xmm7
	jnae	.Lskip_qp_pres
	movsd	%xmm6, 32(%r13, %r15, 1)
.Lskip_qp_pres:

	# qm[7*i + DENS]
	movsd	-32(%rbp), %xmm6
	movsd	(%r14, %r15, 1), %xmm7
	ucomisd	%xmm6, %xmm7
	jnae	.Lskip_qm_dens
	movsd	%xmm6, (%r14, %r15, 1)
.Lskip_qm_dens:

	# qm[7*i + PRES]
	movsd	-40(%rbp), %xmm6
	movsd	32(%r14, %r15, 1), %xmm7
	ucomisd	%xmm6, %xmm7
	jnae	.Lskip_qm_pres
	movsd	%xmm6, 32(%r14, %r15, 1)
.Lskip_qm_pres:

	addq	$1, %rax
	jmp	.Li_loop

.Ldone:
	leaveq
	retq

	.size spark_weno, .-spark_weno
