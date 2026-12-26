	.text
	.globl spark_weno
	.type spark_weno, @function
spark_weno:
	# rdi=n, rsi=q, rdx=flat, xmm0=smalldens, xmm1=smallpres, r8=qm, r9=qp
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$64, %rsp
	andq	$-32, %rsp

	movq	%rdi, %r12   # n
	movq	%rsi, %r13   # q
	movq	%rdx, %r14   # flat
	movsd	%xmm0, -8(%rbp)   # smalldens
	movsd	%xmm1, -16(%rbp)  # smallpres
	movq	%r8,  -24(%rbp)    # qm
	movq	%r9,  -32(%rbp)    # qp

	testq	%r12, %r12
	jle	.Lend

	# Load constants
	movsd	$0x3FF1555555555555, -40(%rbp)  # 13/12
	movsd	$0x3FCA000000000000, -48(%rbp)  # 0.25
	movsd	$0x0008000000000000, -56(%rbp)  # 1e-36
	movsd	$0x3FB999999999999A, -64(%rbp)  # 0.1
	movsd	$0x3FE3333333333333, -72(%rbp)  # 0.6
	movsd	$0x3FD3333333333333, -80(%rbp)  # 0.3
	movsd	$0x3FD5555555555555, -88(%rbp)  # 1/3
	movsd	$0xC002111111111111, -96(%rbp)  # -7/6
	movsd	$0x4002555555555555, -104(%rbp) # 11/6
	movsd	$0xBFE5555555555555, -112(%rbp) # -1/6
	movsd	$0x4005555555555555, -120(%rbp) # 5/6
	movsd	$0x4004555555555555, -128(%rbp) # 2/3
	movsd	$0x3FE0000000000000, -136(%rbp) # 1.0
	movsd	$0x3FF0000000000000, -144(%rbp) # 2.0
	movsd	$0x3FF4000000000000, -152(%rbp) # 4.0
	movsd	$0x3FF8000000000000, -160(%rbp) # 6.0

	movq	$0, %rax    # i = 0

.Louter:
	movq	%rax, %r10  # r10 = i
	movq	%r14, %r11  # r11 = flat
	shlq	$3, %rax
	addq	%r11, %rax
	movsd	(%rax), %xmm0  # xmm0 = f

	movl	$0, %ecx   # v = 0
.Lvar:
	movq	%r10, %r11  # r11 = i
	imulq	$7, %r11
	addq	%r13, %r11  # r11 = &q[7*i]
	
	# s0 = q[7i+v], s1 = q[7(i+1)+v], s2 = q[7(i+2)+v], s3 = q[7(i+3)+v], s4 = q[7(i+4)+v]
	movsd	(%r11, %rcx, 8), %xmm1    # s0
	movsd	8(%r11, %rcx, 8), %xmm2   # s1
	movsd	16(%r11, %rcx, 8), %xmm3  # s2
	movsd	24(%r11, %rcx, 8), %xmm4  # s3
	movsd	32(%r11, %rcx, 8), %xmm5  # s4

	# t = s0 - 2*s1 + s2
	movsd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6
	subsd	%xmm6, %xmm1
	addsd	%xmm3, %xmm1
	movsd	%xmm1, -176(%rbp)  # t1

	# u = s0 - 4*s1 + 3*s2
	movsd	%xmm2, %xmm7
	mulsd	$0x3FF0000000000000, %xmm7  # 2*s1... wait, need 4*s1
	# Actually: 4*s1
	movsd	%xmm2, %xmm7
	addsd	%xmm2, %xmm7
	addsd	%xmm7, %xmm7  # 4*s1
	subsd	%xmm7, %xmm1
	movsd	%xmm3, %xmm7
	addsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm7  # 3*s2
	addsd	%xmm7, %xmm1
	movsd	%xmm1, -184(%rbp)  # u1

	# b1 = (13/12)*(t*t) + 0.25*(u*u)
	movsd	-176(%rbp), %xmm1
	mulsd	%xmm1, %xmm1  # t*t
	movsd	-40(%rbp), %xmm6
	mulsd	%xmm6, %xmm1  # (13/12)*t*t
	movsd	-184(%rbp), %xmm7
	mulsd	%xmm7, %xmm7  # u*u
	movsd	-48(%rbp), %xmm6
	mulsd	%xmm6, %xmm7  # 0.25*u*u
	addsd	%xmm7, %xmm1
	movsd	%xmm1, -192(%rbp)  # b1

	# t = s1 - 2*s2 + s3
	movsd	%xmm3, %xmm6
	addsd	%xmm3, %xmm6  # 2*s2
	subsd	%xmm6, %xmm2  # s1 - 2*s2
	addsd	%xmm4, %xmm2
	movsd	%xmm2, -176(%rbp)  # t2

	# u = s1 - s3
	subsd	%xmm4, %xmm2
	movsd	%xmm2, -184(%rbp)  # u2

	# b2 = (13/12)*(t*t) + 0.25*(u*u)
	movsd	-176(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	-40(%rbp), %xmm6
	mulsd	%xmm6, %xmm1
	movsd	-184(%rbp), %xmm7
	mulsd	%xmm7, %xmm7
	movsd	-48(%rbp), %xmm6
	mulsd	%xmm6, %xmm7
	addsd	%xmm7, %xmm1
	movsd	%xmm1, -200(%rbp)  # b2

	# t = s2 - 2*s3 + s4
	movsd	%xmm4, %xmm6
	addsd	%xmm4, %xmm6  # 2*s3
	subsd	%xmm6, %xmm3  # s2 - 2*s3
	addsd	%xmm5, %xmm3
	movsd	%xmm3, -176(%rbp)  # t3

	# u = 3*s2 - 4*s3 + s4
	movsd	%xmm3, %xmm7
	addsd	%xmm3, %xmm7
	addsd	%xmm7, %xmm7  # 3*s2
	movsd	%xmm4, %xmm6
	addsd	%xmm4, %xmm6
	addsd	%xmm6, %xmm6  # 4*s3
	subsd	%xmm6, %xmm7  # 3*s2 - 4*s3
	addsd	%xmm5, %xmm7
	movsd	%xmm7, -184(%rbp)  # u3

	# b3 = (13/12)*(t*t) + 0.25*(u*u)
	movsd	-176(%rbp), %xmm1
	mulsd	%xmm1, %xmm1
	movsd	-40(%rbp), %xmm6
	mulsd	%xmm6, %xmm1
	movsd	-184(%rbp), %xmm7
	mulsd	%xmm7, %xmm7
	movsd	-48(%rbp), %xmm6
	mulsd	%xmm6, %xmm7
	addsd	%xmm7, %xmm1
	movsd	%xmm1, -208(%rbp)  # b3

	# tau = |b1 - b3|
	movsd	-192(%rbp), %xmm1
	subsd	-208(%rbp), %xmm1
	comisd	$0x0000000000000000, %xmm1
	jge	.Ltau_nonneg
	movsd	%xmm1, %xmm2
	movsd	$0x0000000000000000, %xmm1
	subsd	%xmm2, %xmm1
.Ltau_nonneg:
	movsd	%xmm1, -216(%rbp)  # tau

	# b1 = 1.0 + tau/(b1 + 1e-36)
	movsd	-192(%rbp), %xmm6
	movsd	-56(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	-216(%rbp), %xmm1
	divsd	%xmm6, %xmm1
	movsd	-136(%rbp), %xmm6
	addsd	%xmm6, %xmm1
	movsd	%xmm1, -192(%rbp)  # new b1

	# b2 = 1.0 + tau/(b2 + 1e-36)
	movsd	-200(%rbp), %xmm6
	movsd	-56(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	-216(%rbp), %xmm1
	divsd	%xmm6, %xmm1
	movsd	-136(%rbp), %xmm6
	addsd	%xmm6, %xmm1
	movsd	%xmm1, -200(%rbp)  # new b2

	# b3 = 1.0 + tau/(b3 + 1e-36)
	movsd	-208(%rbp), %xmm6
	movsd	-56(%rbp), %xmm7
	addsd	%xmm7, %xmm6
	movsd	-216(%rbp), %xmm1
	divsd	%xmm6, %xmm1
	movsd	-136(%rbp), %xmm6
	addsd	%xmm6, %xmm1
	movsd	%xmm1, -208(%rbp)  # new b3

	# Compute up
	# a1 = 0.1*b1, a2 = 0.6*b2, a3 = 0.3*b3
	movsd	-192(%rbp), %xmm6
	movsd	-64(%rbp), %xmm7
	mulsd	%xmm7, %xmm6  # a1 = 0.1*b1
	movsd	-200(%rbp), %xmm1
	movsd	-72(%rbp), %xmm2
	mulsd	%xmm2, %xmm1  # a2 = 0.6*b2
	movsd	-208(%rbp), %xmm3
	movsd	-80(%rbp), %xmm4
	mulsd	%xmm4, %xmm3  # a3 = 0.3*b3
	addsd	%xmm1, %xmm6
	addsd	%xmm3, %xmm6
	movsd	-136(%rbp), %xmm1
	divsd	%xmm6, %xmm1  # inv = 1/(a1+a2+a3)

	# up = inv*a1*(2/6*s0 - 7/6*s1 + 11/6*s2) + inv*a2*(-1/6*s1 + 5/6*s2 + 2/6*s3) + inv*a3*(2/6*s2 + 5/6*s3 - 1/6*s4)
	
	# term1 = 2/6*s0 - 7/6*s1 + 11/6*s2
	movsd	-88(%rbp), %xmm6  # 1/3
	mulsd	%xmm1, %xmm6  # This is wrong, need to load s0
	# Let me redo this more carefully
	movsd	(%r11, %rcx, 8), %xmm6    # s0
	movsd	-88(%rbp), %xmm7
	mulsd	%xmm7, %xmm6  # (1/3)*s0
	movsd	8(%r11, %rcx, 8), %xmm1   # s1
	movsd	-96(%rbp), %xmm2
	mulsd	%xmm2, %xmm1  # (-7/6)*s1
	addsd	%xmm1, %xmm6  # (1/3)*s0 + (-7/6)*s1
	movsd	16(%r11, %rcx, 8), %xmm1  # s2
	movsd	-104(%rbp), %xmm2
	mulsd	%xmm2, %xmm1  # (11/6)*s2
	addsd	%xmm1, %xmm6  # term1

	# up_part1 = inv * a1 * term1
	movsd	%xmm6, %xmm1
	# Need a1 value
	movsd	-192(%rbp), %xmm2
	movsd	-64(%rbp), %xmm3
	mulsd	%xmm3, %xmm2  # a1
	movsd	-136(%rbp), %xmm4
	# reload inv
	movsd	-192(%rbp), %xmm5
	movsd	-200(%rbp), %xmm7
	movsd	-208(%rbp), %xmm8
	movsd	-64(%rbp), %xmm9
	mulsd	%xmm9, %xmm5
	movsd	-72(%rbp), %xmm9
	mulsd	%xmm9, %xmm7
	movsd	-80(%rbp), %xmm9
	mulsd	%xmm9, %xmm8
	addsd	%xmm7, %xmm5
	addsd	%xmm8, %xmm5
	movsd	-136(%rbp), %xmm9
	divsd	%xmm5, %xmm9  # inv

	movsd	%xmm2, %xmm1
	mulsd	%xmm6, %xmm1  # a1 * term1
	mulsd	%xmm9, %xmm1  # inv * a1 * term1
	movsd	%xmm1, -224(%rbp)  # up_part1

	# term2 = -1/6*s1 + 5/6*s2 + 2/6*s3
	movsd	8(%r11, %rcx, 8), %xmm6   # s1
	movsd	-112(%rbp), %xmm7
	mulsd	%xmm7, %xmm6  # (-1/6)*s1
	movsd	16(%r11, %rcx, 8), %xmm1  # s2
	movsd	-120(%rbp), %xmm2
	mulsd	%xmm2, %xmm1  # (5/6)*s2
	addsd	%xmm1, %xmm6
	movsd	24(%r11, %rcx, 8), %xmm1  # s3
	movsd	-128(%rbp), %xmm2
	mulsd	%xmm2, %xmm1  # (2/3)*s3
	addsd	%xmm1, %xmm6  # term2

	# up_part2 = inv * a2 * term2
	movsd	-200(%rbp), %xmm2
	movsd	-72(%rbp), %xmm3
	mulsd	%xmm3, %xmm2  # a2
	movsd	%xmm6, %xmm1
	mulsd	%xmm2, %xmm1  # a2 * term2
	mulsd	%xmm9, %xmm1  # inv * a2 * term2
	addsd	-224(%rbp), %xmm1  # up_part1 + up_part2
	movsd	%xmm1, -224(%rbp)

	# term3 = 2/6*s2 + 5/6*s3 - 1/6*s4
	movsd	16(%r11, %rcx, 8), %xmm6   # s2
	movsd	-128(%rbp), %xmm7
	mulsd	%xmm7, %xmm6  # (2/3)*s2
	movsd	24(%r11, %rcx, 8), %xmm1   # s3
	movsd	-120(%rbp), %xmm2
	mulsd	%xmm2, %xmm1  # (5/6)*s3
	addsd	%xmm1, %xmm6
	movsd	32(%r11, %rcx, 8), %xmm1   # s4
	movsd	-112(%rbp), %xmm2
	mulsd	%xmm2, %xmm1  # (-1/6)*s4
	addsd	%xmm1, %xmm6  # term3

	# up_part3 = inv * a3 * term3
	movsd	-208(%rbp), %xmm2
	movsd	-80(%rbp), %xmm3
	mulsd	%xmm3, %xmm2  # a3
	movsd	%xmm6, %xmm1
	mulsd	%xmm2, %xmm1  # a3 * term3
	mulsd	%xmm9, %xmm1  # inv * a3 * term3
	addsd	-224(%rbp), %xmm1  # up

	# up = f*up + (1-f)*s2
	movsd	%xmm1, %xmm6
	mulsd	%xmm0, %xmm6  # f*up
	movsd	-136(%rbp), %xmm1
	subsd	%xmm0, %xmm1  # 1-f
	movsd	16(%r11, %rcx, 8), %xmm2  # s2
	mulsd	%xmm2, %xmm1  # (1-f)*s2
	addsd	%xmm6, %xmm1
	movsd	%xmm1, -232(%rbp)  # up

	# Compute um
	# a1 = 0.3*b1, a2 = 0.6*b2, a3 = 0.1*b3
	movsd	-192(%rbp), %xmm6
	movsd	-80(%rbp), %xmm7
	mulsd	%xmm7, %xmm6  # a1_new = 0.3*b1
	movsd	-200(%rbp), %xmm1
	movsd	-72(%rbp), %xmm2
	mulsd	%xmm2, %xmm1  # a2_new = 0.6*b2
	movsd	-208(%rbp), %xmm3
	movsd	-64(%rbp), %xmm4
	mulsd	%xmm4, %xmm3  # a3_new = 0.1*b3
	addsd	%xmm1, %xmm6
	addsd	%xmm3, %xmm6
	movsd	-136(%rbp), %xmm1
	divsd	%xmm6, %xmm1  # inv_new

	# term1_um = -1/6*s0 + 5/6*s1 + 2/6*s2
	movsd	(%r11, %rcx, 8), %xmm6    # s0
	movsd	-112(%rbp), %xmm7
	mulsd	%xmm7, %xmm6  # (-1/6)*s0
	movsd	8(%r11, %rcx, 8), %xmm1   # s1
	movsd	-120(%rbp), %xmm2
	mulsd	%xmm2, %xmm1  # (5/6)*s1
	addsd	%xmm1, %xmm6
	movsd	16(%r11, %rcx, 8), %xmm1  # s2
	movsd	-128(%rbp), %xmm2
	mulsd	%xmm2, %xmm1  # (2/3)*s2
	addsd	%xmm1, %xmm6  # term1_um

	# um_part1 = inv * a1 * term1_um
	movsd	%xmm6, %xmm1
	mulsd	%xmm6, %xmm1  # Wait, need a1_new
	movsd	-192(%rbp), %xmm2
	movsd	-80(%rbp), %xmm3
	mulsd	%xmm3, %xmm2  # a1_new
	mulsd	%xmm6, %xmm2  # a1_new * term1_um
	mulsd	%xmm1, %xmm2  # inv * a1 * term1_um
	movsd	%xmm2, -240(%rbp)

	# term2_um = 2/6*s1 + 5/6*s2 - 1/6*s3
	movsd	8(%r11, %rcx, 8), %xmm6    # s1
	movsd	-128(%rbp), %xmm7
	mulsd	%xmm7, %xmm6  # (2/3)*s1
	movsd	16(%r11, %rcx, 8), %xmm1   # s2
	movsd	-120(%rbp), %xmm2
	mulsd	%xmm2, %xmm1  # (5/6)*s2
	addsd	%xmm1, %xmm6
	movsd	24(%r11, %rcx, 8), %xmm1   # s3
	movsd	-112(%rbp), %xmm2
	mulsd	%xmm2, %xmm1  # (-1/6)*s3
	addsd	%xmm1, %xmm6  # term2_um

	# um_part2 = inv * a2 * term2_um
	movsd	-200(%rbp), %xmm2
	movsd	-72(%rbp), %xmm3
	mulsd	%xmm3, %xmm2  # a2_new
	movsd	%xmm6, %xmm1
	mulsd	%xmm2, %xmm1  # a2 * term2
	mulsd	%xmm1, %xmm1  # inv * a2 * term2... wait
	# Need inv_new
	movsd	-192(%rbp), %xmm4
	movsd	-200(%rbp), %xmm5
	movsd	-208(%rbp), %xmm7
	movsd	-80(%rbp), %xmm9
	mulsd	%xmm9, %xmm4
	movsd	-72(%rbp), %xmm9
	mulsd	%xmm9, %xmm5
	movsd	-64(%rbp), %xmm9
	mulsd	%xmm9, %xmm7
	addsd	%xmm5, %xmm4
	addsd	%xmm7, %xmm4
	movsd	-136(%rbp), %xmm9
	divsd	%xmm4, %xmm9  # inv_new

	movsd	-200(%rbp), %xmm2
	movsd	-72(%rbp), %xmm3
	mulsd	%xmm3, %xmm2
	movsd	%xmm6, %xmm1
	mulsd	%xmm2, %xmm1
	mulsd	%xmm9, %xmm1
	addsd	-240(%rbp), %xmm1
	movsd	%xmm1, -240(%rbp)

	# term3_um = 11/6*s2 - 7/6*s3 + 2/6*s4
	movsd	16(%r11, %rcx, 8), %xmm6    # s2
	movsd	-104(%rbp), %xmm7
	mulsd	%xmm7, %xmm6  # (11/6)*s2
	movsd	24(%r11, %rcx, 8), %xmm1    # s3
	movsd	-96(%rbp), %xmm2
	mulsd	%xmm2, %xmm1  # (-7/6)*s3
	addsd	%xmm1, %xmm6
	movsd	32(%r11, %rcx, 8), %xmm1    # s4
	movsd	-128(%rbp), %xmm2
	mulsd	%xmm2, %xmm1  # (2/3)*s4
	addsd	%xmm1, %xmm6  # term3_um

	# um_part3 = inv * a3 * term3_um
	movsd	-208(%rbp), %xmm2
	movsd	-64(%rbp), %xmm3
	mulsd	%xmm3, %xmm2  # a3_new
	movsd	%xmm6, %xmm1
	mulsd	%xmm2, %xmm1
	mulsd	%xmm9, %xmm1  # inv_new * a3 * term3
	addsd	-240(%rbp), %xmm1

	# um = f*um + (1-f)*s2
	movsd	%xmm1, %xmm6
	mulsd	%xmm0, %xmm6
	movsd	-136(%rbp), %xmm1
	subsd	%xmm0, %xmm1
	movsd	16(%r11, %rcx, 8), %xmm2
	mulsd	%xmm2, %xmm1
	addsd	%xmm6, %xmm1
	movsd	%xmm1, -248(%rbp)  # um

	# Check (up - s2)*(s2 - um) <= 0
	movsd	-232(%rbp), %xmm6  # up
	movsd	16(%r11, %rcx, 8), %xmm1  # s2
	subsd	%xmm1, %xmm6  # up - s2
	movsd	%xmm1, %xmm2
	movsd	-248(%rbp), %xmm3  # um
	subsd	%xmm3, %xmm2  # s2 - um
	mulsd	%xmm6, %xmm2
	comisd	$0x0000000000000000, %xmm2
	jle	.Lclamp

	movsd	-232(%rbp), %xmm1  # up
	movsd	-248(%rbp), %xmm2  # um
	jmp	.Lstore_faces

.Lclamp:
	movsd	16(%r11, %rcx, 8), %xmm1  # s2 = up = um
	movsd	%xmm1, %xmm2

.Lstore_faces:
	# qp[7*i+v] = up
	movq	-32(%rbp), %r11  # qp
	shlq	$3, %r10
	addq	%r10, %r11
	lea	(%r11, %rcx, 8), %r11
	movsd	%xmm1, (%r11)

	# qm[7*i+v] = um
	movq	-24(%rbp), %r11  # qm
	movq	%r10, %rax
	shlq	$3, %rax
	addq	%r11, %rax
	lea	(%rax, %rcx, 8), %r11
	movsd	%xmm2, (%r11)

	incl	%ecx
	cmpl	$7, %ecx
	jl	.Lvar

	# After all 7 vars, clamp density and pressure
	# qp[7*i+DENS] < smalldens ?
	movq	-32(%rbp), %r11  # qp
	shlq	$3, %r10
	addq	%r10, %r11
	movsd	(%r11), %xmm6  # DENS=0
	movsd	-8(%rbp), %xmm1  # smalldens
	comisd	%xmm1, %xmm6
	jnl	.Ldens_qp_done
	movsd	%xmm1, (%r11)
.Ldens_qp_done:

	# qp[7*i+PRES] < smallpres ?
	movq	-32(%rbp), %r11
	shlq	$3, %r10
	addq	%r10, %r11
	movq	$4, %rax
	salq	$3, %rax
	lea	(%r11, %rax), %r11
	movsd	(%r11), %xmm6
	movsd	-16(%rbp), %xmm1  # smallpres
	comisd	%xmm1, %xmm6
	jnl	.Lpres_qp_done
	movsd	%xmm1, (%r11)
.Lpres_qp_done:

	# qm[7*i+DENS] < smalldens ?
	movq	-24(%rbp), %r11  # qm
	movq	%r10, %rax
	shlq	$3, %rax
	addq	%r11, %r11
	movsd	(%r11), %xmm6
	movsd	-8(%rbp), %xmm1
	comisd	%xmm1, %xmm6
	jnl	.Ldens_qm_done
	movsd	%xmm1, (%r11)
.Ldens_qm_done:

	# qm[7*i+PRES] < smallpres ?
	movq	-24(%rbp), %r11
	movq	%r10, %rax
	shlq	$3, %rax
	addq	%r11, %r11
	movq	$4, %rcx
	salq	$3, %rcx
	lea	(%r11, %rcx), %r11
	movsd	(%r11), %xmm6
	movsd	-16(%rbp), %xmm1
	comisd	%xmm1, %xmm6
	jnl	.Lpres_qm_done
	movsd	%xmm1, (%r11)
.Lpres_qm_done:

	incl	%rax
	cmpq	%r12, %rax
	jl	.Louter

.Lend:
	addq	$64, %rsp
	movq	%rbp, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

.size spark_weno, .-spark_weno
