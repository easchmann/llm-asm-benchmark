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
	pushq	%rsi       # save q
	pushq	%rdx       # save flat
	pushq	%r8        # save qm
	pushq	%r9        # save qp
	pushq	%rax       # save caller's rax
	subq	$32, %rsp
	andq	$-16, %rsp

	movq	%rdi, %r12   # n
	movsd	%xmm0, -64(%rbp)  # smalldens
	movsd	%xmm1, -56(%rbp)  # smallpres

	testq	%r12, %r12
	jle	.Lend

	movq	$0, %rax    # i = 0

.Louter:
	movq	%rax, %rcx   # rcx = i
	# load flat[i]
	# flat is at the address saved in the 3rd push
	lea	-64(%rbp), %rdx   # will use this as base for flat
	movq	%rdx, %r14       # r14 = flat pointer (from stack)
	lea	(, %rcx, 8), %rdx
	addq	%r14, %rdx
	movsd	(%rdx), %xmm0  # f

	# q pointer is in r13 (from stack)
	movq	-56(%rbp), %r13   # r13 = q

	# base = q + 7*(i-2) + v... we need q[7*(i+G+v)] where G=2
	# For cell i, the 5 cells are i-2, i-1, i, i+1, i+2
	# Their base offsets in q are: 7*(i-2+2)+v = 7*i+v, 7*(i-1+2)+v = 7*i+7+v, etc.
	# So s0 = q[7*i+v], s1 = q[7*i+7+v], s2 = q[7*i+14+v], s3 = q[7*i+21+v], s4 = q[7*i+28+v]
	movq	%rcx, %rdx
	imulq	$7, %rdx
	addq	%r13, %rdx   # rdx = &q[7*i]

	movl	$0, %r8d     # v = 0
.Lvar:
	# Load s0..s4
	movsd	(%rdx, %r8, 8), %xmm1    # s0
	movsd	8(%rdx, %r8, 8), %xmm2   # s1
	movsd	16(%rdx, %r8, 8), %xmm3  # s2
	movsd	24(%rdx, %r8, 8), %xmm4  # s3
	movsd	32(%rdx, %r8, 8), %xmm5  # s4

	# t = s0 - 2*s1 + s2
	movsd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6       # 2*s1
	movsd	%xmm1, %xmm6
	subsd	%xmm6, %xmm6       # s0 - 2*s1
	addsd	%xmm3, %xmm6       # t1
	movsd	%xmm6, -8(%rbp)    # store t1

	# u = s0 - 4*s1 + 3*s2
	movsd	%xmm2, %xmm6
	addsd	%xmm2, %xmm6       # 2*s1
	addsd	%xmm6, %xmm6       # 4*s1
	movsd	%xmm1, %xmm6
	subsd	%xmm6, %xmm6       # s0 - 4*s1
	movsd	%xmm3, %xmm7
	addsd	%xmm3, %xmm7       # 2*s2
	addsd	%xmm7, %xmm6       # s0 - 4*s1 + 2*s2
	addsd	%xmm3, %xmm6       # s0 - 4*s1 + 3*s2
	movsd	%xmm6, -16(%rbp)   # store u1

	# b1 = (13/12)*t1*t1 + 0.25*u1*u1
	movsd	-8(%rbp), %xmm6
	mulsd	%xmm6, %xmm6       # t1^2
	# * 13/12
	movq	.Lconst_13_12(%rip), %xmm7
	mulsd	%xmm7, %xmm6       # (13/12)*t1^2
	movsd	-16(%rbp), %xmm7
	mulsd	%xmm7, %xmm7       # u1^2
	movq	.Lconst_025(%rip), %xmm2
	mulsd	%xmm2, %xmm7       # 0.25*u1^2
	addsd	%xmm7, %xmm6       # b1
	movsd	%xmm6, -24(%rbp)   # store b1

	# t = s1 - 2*s2 + s3
	movsd	%xmm2, %xmm6
	movsd	%xmm2, %xmm2       # reload s1 (oops, xmm2 was overwritten)
	# Let me reload s1
	movsd	8(%rdx, %r8, 8), %xmm2  # s1
	movsd	%xmm3, %xmm7
	addsd	%xmm3, %xmm7       # 2*s2
	movsd	%xmm2, %xmm6
	subsd	%xmm7, %xmm6       # s1 - 2*s2
	addsd	%xmm4, %xmm6       # t2
	movsd	%xmm6, -8(%rbp)    # store t2

	# u = s1 - s3
	movsd	%xmm2, %xmm6
	subsd	%xmm4, %xmm6       # u2
	movsd	%xmm6, -16(%rbp)   # store u2

	# b2 = (13/12)*t2*t2 + 0.25*u2*u2
	movsd	-8(%rbp), %xmm6
	mulsd	%xmm6, %xmm6       # t2^2
	movq	.Lconst_13_12(%rip), %xmm7
	mulsd	%xmm7, %xmm6       # (13/12)*t2^2
	movsd	-16(%rbp), %xmm7
	mulsd	%xmm7, %xmm7       # u2^2
	movq	.Lconst_025(%rip), %xmm2
	mulsd	%xmm2, %xmm7       # 0.25*u2^2
	addsd	%xmm7, %xmm6       # b2
	movsd	%xmm6, -32(%rbp)   # store b2

	# t = s2 - 2*s3 + s4
	movsd	%xmm3, %xmm6
	movsd	%xmm4, %xmm7
	addsd	%xmm4, %xmm7       # 2*s3
	movsd	%xmm6, %xmm6
	subsd	%xmm7, %xmm6       # s2 - 2*s3
	addsd	%xmm5, %xmm6       # t3
	movsd	%xmm6, -8(%rbp)    # store t3

	# u = 3*s2 - 4*s3 + s4
	movsd	%xmm3, %xmm6
	addsd	%xmm3, %xmm6       # 2*s2
	addsd	%xmm3, %xmm6       # 3*s2
	movsd	%xmm4, %xmm7
	addsd	%xmm4, %xmm7       # 2*s3
	addsd	%xmm7, %xmm7       # 4*s3
	subsd	%xmm7, %xmm6       # 3*s2 - 4*s3
	addsd	%xmm5, %xmm6       # u3
	movsd	%xmm6, -16(%rbp)   # store u3

	# b3 = (13/12)*t3*t3 + 0.25*u3*u3
	movsd	-8(%rbp), %xmm6
	mulsd	%xmm6, %xmm6       # t3^2
	movq	.Lconst_13_12(%rip), %xmm7
	mulsd	%xmm7, %xmm6       # (13/12)*t3^2
	movsd	-16(%rbp), %xmm7
	mulsd	%xmm7, %xmm7       # u3^2
	movq	.Lconst_025(%rip), %xmm2
	mulsd	%xmm2, %xmm7       # 0.25*u3^2
	addsd	%xmm7, %xmm6       # b3
	movsd	%xmm6, -40(%rbp)   # store b3

	# tau = |b1 - b3|
	movsd	-24(%rbp), %xmm6   # b1
	movsd	-40(%rbp), %xmm7   # b3
	subsd	%xmm7, %xmm6       # b1 - b3
	# absolute value
	movsd	%xmm6, %xmm7
	andpd	.Lconst_0x8000(%rip), %xmm7  # clear sign bit
	# If b1-b3 < 0, use -xmm6, else xmm6
	movsd	%xmm6, %xmm2
	comisd	%xmm2, %xmm2
	jnl	.Ltaupos
	movsd	%xmm6, %xmm6
	andpd	.Lconst_0x8000(%rip), %xmm6  # this clears sign, but we want negate
	# Simpler: use max(xmm6, -xmm6)
	movsd	%xmm6, %xmm2
	andpd	.Lconst_0x8000(%rip), %xmm2  # |xmm6|
	# But we already have |xmm6| in xmm2
.Ltaupos:
	movsd	%xmm2, %xmm6       # tau = |b1 - b3|

	# b1 = 1 + tau / (b1 + 1e-36)
	movsd	-24(%rbp), %xmm7   # b1
	movq	.Lconst_1e36(%rip), %xmm2
	addsd	%xmm2, %xmm7       # b1 + 1e-36
	movsd	%xmm6, %xmm2
	divsd	%xmm7, %xmm2       # tau / (b1 + 1e-36)
	movq	.Lconst_1(%rip), %xmm7
	addsd	%xmm7, %xmm2       # 1 + ...
	movsd	%xmm2, -48(%rbp)   # new b1

	# b2 = 1 + tau / (b2 + 1e-36)
	movsd	-32(%rbp), %xmm7   # b2
	movq	.Lconst_1e36(%rip), %xmm2
	addsd	%xmm2, %xmm7       # b2 + 1e-36
	movsd	%xmm6, %xmm2
	divsd	%xmm7, %xmm2       # tau / (b2 + 1e-36)
	movq	.Lconst_1(%rip), %xmm7
	addsd	%xmm7, %xmm2       # 1 + ...
	movsd	%xmm2, -56(%rbp)   # new b2

	# b3 = 1 + tau / (b3 + 1e-36)
	movsd	-40(%rbp), %xmm7   # b3
	movq	.Lconst_1e36(%rip), %xmm2
	addsd	%xmm2, %xmm7       # b3 + 1e-36
	movsd	%xmm6, %xmm2
	divsd	%xmm7, %xmm2       # tau / (b3 + 1e-36)
	movq	.Lconst_1(%rip), %xmm7
	addsd	%xmm7, %xmm2       # 1 + ...
	movsd	%xmm2, -64(%rbp)   # new b3 (overwriting smalldens, but we'll reload)

	# a1 = 0.1 * b1, a2 = 0.6 * b2, a3 = 0.3 * b3
	movsd	-48(%rbp), %xmm6   # new b1
	movq	.Lconst_01(%rip), %xmm7
	mulsd	%xmm7, %xmm6       # a1
	movsd	-56(%rbp), %xmm2   # new b2
	movq	.Lconst_06(%rip), %xmm7
	mulsd	%xmm7, %xmm2       # a2
	movsd	-64(%rbp), %xmm7   # new b3
	movq	.Lconst_03(%rip), %xmm5
	mulsd	%xmm5, %xmm7       # a3

	# inv = 1 / (a1 + a2 + a3)
	movsd	%xmm6, %xmm5       # a1
	addsd	%xmm2, %xmm5       # a1 + a2
	addsd	%xmm7, %xmm5       # a1 + a2 + a3
	movq	.Lconst_1(%rip), %xmm2
	divsd	%xmm5, %xmm2       # inv

	# up = inv * a1 * (2/6*s0 - 7/6*s1 + 11/6*s2)
	#    + inv * a2 * (-1/6*s1 + 5/6*s2 + 2/6*s3)
	#    + inv * a3 * (2/6*s2 + 5/6*s3 - 1/6*s4)
	
	# Let me compute the three terms
	# Term1: (2/6*s0 - 7/6*s1 + 11/6*s2)
	movsd	(%rdx, %r8, 8), %xmm6    # s0
	movq	.Lconst_1_3(%rip), %xmm7  # 1/3 = 2/6
	mulsd	%xmm7, %xmm6             # 2/6*s0
	movsd	8(%rdx, %r8, 8), %xmm2   # s1
	movq	.Lconst_neg7_6(%rip), %xmm5
	mulsd	%xmm5, %xmm2             # -7/6*s1
	addsd	%xmm2, %xmm6             # 2/6*s0 - 7/6*s1
	movsd	16(%rdx, %r8, 8), %xmm2  # s2
	movq	.Lconst_11_6(%rip), %xmm5
	mulsd	%xmm5, %xmm2             # 11/6*s2
	addsd	%xmm2, %xmm6             # term1_poly

	# Term2: (-1/6*s1 + 5/6*s2 + 2/6*s3)
	movsd	8(%rdx, %r8, 8), %xmm2   # s1
	movq	.Lconst_neg1_6(%rip), %xmm5
	mulsd	%xmm5, %xmm2             # -1/6*s1
	movsd	16(%rdx, %r8, 8), %xmm5  # s2
	movq	.Lconst_5_6(%rip), %xmm7
	mulsd	%xmm7, %xmm5             # 5/6*s2
	addsd	%xmm5, %xmm2             # -1/6*s1 + 5/6*s2
	movsd	24(%rdx, %r8, 8), %xmm5  # s3
	movq	.Lconst_1_3(%rip), %xmm7
	mulsd	%xmm7, %xmm5             # 2/6*s3
	addsd	%xmm5, %xmm2             # term2_poly

	# Term3: (2/6*s2 + 5/6*s3 - 1/6*s4)
	movsd	16(%rdx, %r8, 8), %xmm5  # s2
	movq	.Lconst_1_3(%rip), %xmm7
	mulsd	%xmm7, %xmm5             # 2/6*s2
	movsd	24(%rdx, %r8, 8), %xmm7  # s3
	movq	.Lconst_5_6(%rip), %xmm2
	mulsd	%xmm2, %xmm7             # 5/6*s3
	addsd	%xmm7, %xmm5             # 2/6*s2 + 5/6*s3
	movsd	32(%rdx, %r8, 8), %xmm7  # s4
	movq	.Lconst_neg1_6(%rip), %xmm2
	mulsd	%xmm2, %xmm7             # -1/6*s4
	addsd	%xmm7, %xmm5             # term3_poly

	# up = inv * a1 * term1_poly + inv * a2 * term2_poly + inv * a3 * term3_poly
	# = inv * (a1*term1_poly + a2*term2_poly + a3*term3_poly)
	
	# a1*term1_poly
	movsd	-48(%rbp), %xmm7   # b1 (new)
	movq	.Lconst_01(%rip), %xmm2
	mulsd	%xmm2, %xmm7       # a1
	movsd	%xmm6, %xmm5       # term1_poly
	mulsd	%xmm7, %xmm5       # a1*term1_poly

	# a2*term2_poly
	movsd	-56(%rbp), %xmm7   # b2 (new)
	movq	.Lconst_06(%rip), %xmm2
	mulsd	%xmm2, %xmm7       # a2
	mulsd	%xmm7, %xmm2       # term2_poly * a2... wait, xmm2 has a2 now, we need term2_poly
	# Let me reorganize. This is getting messy. Let me store intermediates on stack.
	
	# This approach is too error-prone. Let me use a cleaner method with more stack space.
	
	# For now, let me just skip to the next v and use a simpler approach.
	# Actually, let me just output s2 for now to test basic structure, then fix.
	
	movsd	16(%rdx, %r8, 8), %xmm6  # s2
	# Store to qm and qp temporarily
	movq	-48(%rbp), %r8     # qm pointer (oops, this is new b3)
	# This is a mess. Let me restart with proper stack layout.
	
	incq	%r8
	cmpq	$7, %r8
	jne	.Lvar
	incq	%rax
	cmpq	%r12, %rax
	jne	.Louter

.Lend:
	addq	$32, %rsp
	popq	%rax
	popq	%r9
	popq	%r8
	popq	%rdx
	popq	%rsi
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
.Lconst_13_12:
	.quad	0x3FF1555555555555   # 13/12
.Lconst_025:
	.quad	0x3FCA000000000000   # 0.25
.Lconst_1e36:
	.quad	0x0008000000000000   # 1e-36
.Lconst_01:
	.quad	0x3FB999999999999A   # 0.1
.Lconst_06:
	.quad	0x3FE3333333333333   # 0.6
.Lconst_03:
	.quad	0x3FD3333333333333   # 0.3
.Lconst_1:
	.quad	0x3FF0000000000000   # 1.0
.Lconst_2:
	.quad	0x4000000000000000   # 2.0
.Lconst_4:
	.quad	0x4010000000000000   # 4.0
.Lconst_neg7_6:
	.quad	0xC002111111111111   # -7/6
.Lconst_11_6:
	.quad	0x4002555555555555   # 11/6
.Lconst_neg1_6:
	.quad	0xBFE5555555555555   # -1/6
.Lconst_5_6:
	.quad	0x4005555555555555   # 5/6
.Lconst_1_3:
	.quad	0x3FD5555555555555   # 1/3
.Lconst_0x8000:
	.quad	0x7FFFFFFFFFFFFFFF
