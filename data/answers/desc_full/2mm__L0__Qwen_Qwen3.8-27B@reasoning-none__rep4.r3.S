	.text
	.globl mm2
	.type mm2, @function
mm2:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r8
	pushq	%r9
	pushq	%r10
	pushq	%r11
	pushq	%rax
	subq	$16, %rsp

	# Arguments on stack (from original rbp):
	# rbp+0  = saved rbp
	# rbp+8  = return address
	# rbp+16 = C (double *)
	# rbp+24 = D (double *)

	# Save all parameters into local memory for easy access
	# Using offsets from rbp (negative = local)
	# -8  = ni
	# -16 = nj
	# -24 = nk
	# -32 = nl
	# -40 = alpha (8 bytes)
	# -48 = beta (8 bytes)
	# -56 = tmp
	# -64 = A
	# -72 = B
	# -80 = C
	# -88 = D

	movq	%rdi, -8(%rbp)
	movq	%rsi, -16(%rbp)
	movq	%rdx, -24(%rbp)
	movq	%rcx, -32(%rbp)
	movsd	%xmm0, -40(%rbp)
	movsd	%xmm1, -48(%rbp)
	movq	%r8, -56(%rbp)
	movq	%r9, -64(%rbp)
	movq	%r10, -72(%rbp)
	movq	(%rbp+16), %r10
	movq	%r10, -80(%rbp)
	movq	(%rbp+24), %r10
	movq	%r10, -88(%rbp)

	# === Part 1: Compute tmp = alpha * (A * B) ===
	# for i in 0..ni:
	#   for j in 0..nj:
	#     tmp[i][j] = sum_k alpha * A[i][k] * B[k][j]

	movq	$0, %r12          # i = 0
.L1_i:
	cmpq	-8(%rbp), %r12
	jge	.L1_end_i

	# A_i = A + i * nk
	movq	-64(%rbp), %r13   # r13 = A
	movq	%r12, %r14
	imulq	-24(%rbp), %r14  # r14 = i * nk
	leaq	(,%r14,8), %r14   # r14 = i * nk * 8
	addq	%r13, %r14        # r14 = A + i * nk (pointer to A[i][0])

	movq	$0, %r15          # j = 0
.L1_j:
	cmpq	-16(%rbp), %r15
	jge	.L1_next_i

	# tmp_ij = tmp + i * nj + j
	movq	-56(%rbp), %r11   # r11 = tmp
	movq	%r12, %r10
	imulq	-16(%rbp), %r10  # r10 = i * nj
	addq	%r15, %r10        # r10 = i * nj + j
	leaq	(,%r10,8), %r10   # r10 = (i * nj + j) * 8
	addq	%r11, %r10        # r10 = pointer to tmp[i][j]

	xorpd	%xmm0, %xmm0     # accumulator = 0.0

	movq	$0, %r9           # k = 0
.L1_k:
	cmpq	-24(%rbp), %r9
	jge	.L1_ke

	# A[i][k] = A_i + k * 8
	leaq	(%r14,%r9,8), %rax
	movsd	(%rax), %xmm1

	# B[k][j] = B + k * nj + j
	movq	-72(%rbp), %rax   # rax = B
	movq	%r9, %rbx
	imulq	-16(%rbp), %rbx  # rbx = k * nj
	addq	%r15, %rbx        # rbx = k * nj + j
	leaq	(,%rbx,8), %rbx   # rbx = (k * nj + j) * 8
	addq	%rax, %rbx        # rbx = pointer to B[k][j]
	movsd	(%rbx), %xmm2

	# product = A[i][k] * B[k][j]
	mulsd	%xmm1, %xmm2

	# product *= alpha
	movsd	-40(%rbp), %xmm3
	mulsd	%xmm3, %xmm2

	# accumulator += product
	addsd	%xmm2, %xmm0

	incq	%r9
	jmp	.L1_k
.L1_ke:

	movsd	%xmm0, (%r10)   # tmp[i][j] = accumulator

	incq	%r15
	jmp	.L1_j
.L1_next_i:

	incq	%r12
	jmp	.L1_i
.L1_end_i:

	# === Part 2: D = beta * D + (tmp * C) ===
	# for i in 0..ni:
	#   for j in 0..nl:
	#     D[i][j] *= beta
	#     D[i][j] += sum_k tmp[i][k] * C[k][j]

	movq	$0, %r12          # i = 0
.L2_i:
	cmpq	-8(%rbp), %r12
	jge	.L2_end_i

	# tmp_i = tmp + i * nj
	movq	-56(%rbp), %r13   # r13 = tmp
	movq	%r12, %r14
	imulq	-16(%rbp), %r14  # r14 = i * nj
	leaq	(,%r14,8), %r14   # r14 = i * nj * 8
	addq	%r13, %r14        # r14 = pointer to tmp[i][0]

	# D_i = D + i * nl
	movq	-88(%rbp), %r11   # r11 = D
	movq	%r12, %r10
	imulq	-32(%rbp), %r10  # r10 = i * nl
	leaq	(,%r10,8), %r10   # r10 = i * nl * 8
	addq	%r11, %r10        # r10 = pointer to D[i][0]

	movq	$0, %r15          # j = 0
.L2_j:
	cmpq	-32(%rbp), %r15
	jge	.L2_next_i

	# D_ij = D_i + j * 8
	leaq	(%r10,%r15,8), %rax

	# D[i][j] *= beta
	movsd	(%rax), %xmm0
	movsd	-48(%rbp), %xmm1
	mulsd	%xmm1, %xmm0

	xorpd	%xmm2, %xmm2     # accumulator = 0.0

	movq	$0, %r9           # k = 0
.L2_k:
	cmpq	-16(%rbp), %r9
	jge	.L2_ke

	# tmp[i][k] = tmp_i + k * 8
	leaq	(%r14,%r9,8), %rbx
	movsd	(%rbx), %xmm3

	# C[k][j] = C + k * nl + j
	movq	-80(%rbp), %rcx   # rcx = C
	movq	%r9, %r8
	imulq	-32(%rbp), %r8   # r8 = k * nl
	addq	%r15, %r8         # r8 = k * nl + j
	leaq	(,%r8,8), %r8     # r8 = (k * nl + j) * 8
	addq	%rcx, %r8         # r8 = pointer to C[k][j]
	movsd	(%r8), %xmm4

	# product = tmp[i][k] * C[k][j]
	mulsd	%xmm3, %xmm4

	# accumulator += product
	addsd	%xmm4, %xmm2

	incq	%r9
	jmp	.L2_k
.L2_ke:

	# D[i][j] = D[i][j] * beta + accumulator
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%rax)

	incq	%r15
	jmp	.L2_j
.L2_next_i:

	incq	%r12
	jmp	.L2_i
.L2_end_i:

	# Epilogue
	addq	$16, %rsp
	popq	%rax
	popq	%r11
	popq	%r10
	popq	%r9
	popq	%r8
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size mm2, .-mm2
