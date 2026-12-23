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

	# Allocate space for saved caller-saved registers
	subq	$88, %rsp

	# Save caller-saved integer registers we'll use
	movq	%rdi, -8(%rbp)
	movq	%rsi, -16(%rbp)
	movq	%rdx, -24(%rbp)
	movq	%rcx, -32(%rbp)
	movq	%r8,  -40(%rbp)
	movq	%r9,  -48(%rbp)
	movq	%r10, -56(%rbp)
	movq	%r11, -64(%rbp)

	# Get stack arguments: C is at 40(%rbp), D is at 48(%rbp)
	# (after the 8 bytes for return address and 8*8 for pushed registers + 88 sub)
	# Actually, let me just use the original %rsp before our pushes.
	# The arguments C and D are on the stack at positions relative to the original %rsp.

	# Let me use a simpler approach: save all arguments at the start

	# Original stack layout after call:
	# [rsp+0] = return address
	# [rsp+8] = C (double pointer)
	# [rsp+16] = D (double pointer)

	# After our pushes:
	# We pushed rbp, rbx, r12-r15, then subq $88
	# So original %rsp is at %rbp - 8*6 = %rbp - 48
	# Wait, let me just reload from the known positions.

	# Let me just use registers for everything and be careful.

	movq	-8(%rbp),  %r12   # ni
	movq	-16(%rbp), %r13   # nj
	movq	-24(%rbp), %r14   # nk
	movq	-32(%rbp), %r15   # nl
	movq	-40(%rbp), %rbx   # tmp
	movq	-48(%rbp), %r10   # A
	movq	-56(%rbp), %r11   # B
	# C and D are on the original stack
	movq	8(%rbp-48), %rax  # C - this is wrong
	movq	16(%rbp-48), %rax # D

	# Hmm, this is getting complicated. Let me use a different strategy.
	# I'll save C and D right away to memory locations I control.

	# The original %rsp (before our pushes) had:
	# [0] = return addr
	# [8] = C
	# [16] = D
	# [24] = padding? No, System V ABI puts extra args on stack.
	# After push %rbp, %rsp points to return address.
	# So [rbp] = return address (no wait, movq %rsp, %rbp was after push)
	# Actually: push %rbp saves old rbp, then movq %rsp, %rbp
	# So %rbp points to the saved old %rbp
	# [rbp+8] = return address
	# [rbp+16] = C
	# [rbp+24] = D

	movq	(%rbp+16), %rax
	movq	%rax, -72(%rbp)  # save C
	movq	(%rbp+24), %rax
	movq	%rax, -80(%rbp)  # save D

	# Now all pointers are in memory relative to %rbp:
	# -8(%rbp)  = ni
	# -16(%rbp) = nj
	# -24(%rbp) = nk
	# -32(%rbp) = nl
	# -40(%rbp) = tmp
	# -48(%rbp) = A
	# -56(%rbp) = B
	# -72(%rbp) = C
	# -80(%rbp) = D
	# -88(%rbp) = alpha (we'll store it)
	# -96(%rbp) = beta

	movsd	%xmm0, -88(%rbp)
	movsd	%xmm1, -96(%rbp)

	# === First part: compute tmp[i][j] = sum_k alpha * A[i][k] * B[k][j] ===
	movq	$0, %rax        # i = 0
.L1_i:
	cmpq	-8(%rbp), %rax
	jge	.L1_end
	movq	%rax, %rcx     # i

	# A_i = A + i * nk
	movq	-48(%rbp), %r8
	movq	%rcx, %r9
	imulq	-24(%rbp), %r9
	addq	%r9, %r8       # r8 = A_i base

	movq	$0, %r9        # j = 0
.L1_j:
	cmpq	-16(%rbp), %r9
	jge	.L1_next_i
	movq	%r9, %rdx      # j

	# tmp_ij = tmp + i * nj + j
	movq	-40(%rbp), %r11
	movq	%rcx, %r10
	imulq	-16(%rbp), %r10
	addq	%r9, %r10
	addq	%r10, %r11     # r11 = tmp_ij address

	xorpd	%xmm0, %xmm0   # accumulator = 0

	movq	$0, %r10      # k = 0
.L1_k:
	cmpq	-24(%rbp), %r10
	jge	.L1_ke

	# A[i][k] = A_i + k*8
	movq	%r8, %r15
	movq	%r10, %rax
	sall	$3, %rax
	addq	%rax, %r15
	movsd	(%r15), %xmm1

	# B[k][j] = B + k*nj + j
	movq	-56(%rbp), %r15
	movq	%r10, %rax
	imulq	-16(%rbp), %rax
	addq	%r9, %rax
	sall	$3, %rax
	addq	%rax, %r15
	movsd	(%r15), %xmm2

	mulsd	%xmm1, %xmm2
	movsd	-88(%rbp), %xmm3
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm0

	incq	%r10
	jmp	.L1_k
.L1_ke:
	movsd	%xmm0, (%r11)  # store tmp[i][j]
	incq	%r9
	jmp	.L1_j
.L1_next_i:
	incq	%rax
	jmp	.L1_i
.L1_end:

	# === Second part: D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j] ===
	movq	$0, %rax        # i = 0
.L2_i:
	cmpq	-8(%rbp), %rax
	jge	.L2_end
	movq	%rax, %rcx     # i

	# tmp_i = tmp + i * nj
	movq	-40(%rbp), %r8
	movq	%rcx, %r9
	imulq	-16(%rbp), %r9
	addq	%r9, %r8       # r8 = tmp_i base

	# D_i = D + i * nl
	movq	-80(%rbp), %r10
	movq	%rcx, %r11
	imulq	-32(%rbp), %r11
	addq	%r11, %r10     # r10 = D_i base

	movq	$0, %r9        # j = 0
.L2_j:
	cmpq	-32(%rbp), %r9
	jge	.L2_next_i
	movq	%r9, %rdx      # j

	# D_ij = D_i + j*8
	movq	%r10, %r11
	movq	%r9, %rax
	sall	$3, %rax
	addq	%rax, %r11     # r11 = D_ij address

	# D[i][j] *= beta
	movsd	(%r11), %xmm0
	movsd	-96(%rbp), %xmm1
	mulsd	%xmm1, %xmm0
	movsd	%xmm0, (%r11)

	xorpd	%xmm2, %xmm2   # accumulator = 0

	movq	$0, %r10      # k = 0
.L2_k:
	cmpq	-16(%rbp), %r10
	jge	.L2_ke

	# tmp[i][k] = tmp_i + k*8
	movq	%r8, %r15
	movq	%r10, %rax
	sall	$3, %rax
	addq	%rax, %r15
	movsd	(%r15), %xmm3

	# C[k][j] = C + k*nl + j
	movq	-72(%rbp), %r15
	movq	%r10, %rax
	imulq	-32(%rbp), %rax
	addq	%r9, %rax
	sall	$3, %rax
	addq	%rax, %r15
	movsd	(%r15), %xmm4

	mulsd	%xmm3, %xmm4
	addsd	%xmm4, %xmm2

	incq	%r10
	jmp	.L2_k
.L2_ke:
	# D[i][j] += accumulator
	movsd	(%r11), %xmm0
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%r11)

	incq	%r9
	jmp	.L2_j
.L2_next_i:
	incq	%rax
	jmp	.L2_i
.L2_end:

	# Cleanup
	leave
	ret
	.size mm2, .-mm2
