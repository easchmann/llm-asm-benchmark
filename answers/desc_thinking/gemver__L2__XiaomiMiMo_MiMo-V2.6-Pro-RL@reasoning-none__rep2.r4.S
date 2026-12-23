	.text
	.globl	gemver
	.type	gemver, @function
gemver:
	# SysV args: rdi=n, xmm0=alpha, xmm1=beta, rsi=A, rdx=u1, rcx=v1,
	# r8=u2, r9=v2, stack: w, x, y, z

	pushq	%rbx
	pushq	%rbp
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15

	subq	$96, %rsp

	# Layout on frame (rsp-relative):
	# 0: n, 8: A, 16: u1, 24: v1, 32: u2, 40: v2,
	# 48: w, 56: x, 64: y, 72: z, 80: alpha, 88: beta

	movq	%rdi, 0(%rsp)
	movq	%rsi, 8(%rsp)
	movq	%rdx, 16(%rsp)
	movq	%rcx, 24(%rsp)
	movq	%r8,  32(%rsp)
	movq	%r9,  40(%rsp)
	movsd	%xmm0, 80(%rsp)
	movsd	%xmm1, 88(%rsp)

	# Stack args: at entry rsp0, w at rsp0+8, x at rsp0+16,
	# y at rsp0+24, z at rsp0+32.
	# Now rsp = rsp0 - 48 - 96 = rsp0 - 144.
	# => rsp0 = rsp + 144.
	movq	152(%rsp), %rax
	movq	%rax, 48(%rsp)       # w
	movq	160(%rsp), %rax
	movq	%rax, 56(%rsp)       # x
	movq	168(%rsp), %rax
	movq	%rax, 64(%rsp)       # y
	movq	176(%rsp), %rax
	movq	%rax, 72(%rsp)       # z

	movq	0(%rsp), %rbx        # n

	################################################################################
	# Step 1: A = A + u1*v1^T + u2*v2^T
	################################################################################
	xorq	%r10, %r10
.L_s1_row:
	cmpq	%rbx, %r10
	jge	.L_s1_done

	# xmm0 = u1[i], xmm1 = u2[i] (scalars)
	movq	16(%rsp), %rax       # u1
	movsd	(%rax, %r10, 8), %xmm0
	movq	32(%rsp), %rax       # u2
	movsd	(%rax, %r10, 8), %xmm1

	# row pointer in rdi = &A[i*n]
	movq	%r10, %rdi
	imulq	%rbx, %rdi
	salq	$3, %rdi
	addq	8(%rsp), %rdi

	movq	24(%rsp), %r12       # v1
	movq	40(%rsp), %r13       # v2

	xorq	%r11, %r11           # j
.L_s1_j:
	cmpq	%rbx, %r11
	jge	.L_s1_next

	movsd	(%r12, %r11, 8), %xmm2   # v1[j]
	mulsd	%xmm0, %xmm2
	movsd	(%r13, %r11, 8), %xmm3   # v2[j]
	mulsd	%xmm1, %xmm3
	addsd	%xmm2, %xmm3
	movsd	(%rdi, %r11, 8), %xmm4   # A[i,j]
	addsd	%xmm3, %xmm4
	movsd	%xmm4, (%rdi, %r11, 8)

	incq	%r11
	jmp	.L_s1_j

.L_s1_next:
	incq	%r10
	jmp	.L_s1_row

.L_s1_done:

	################################################################################
	# Step 2: x = x + beta * A^T * y + z
	# x[i] += beta * sum_j A[j*n + i] * y[j] + z[i]
	################################################################################
	movq	0(%rsp), %rbx
	movsd	88(%rsp), %xmm15     # beta

	xorq	%r10, %r10           # i
.L_s2_i:
	cmpq	%rbx, %r10
	jge	.L_s2_done

	pxor	%xmm6, %xmm6         # acc

	# rdi = &A[i]
	movq	%r10, %rdi
	salq	$3, %rdi
	addq	8(%rsp), %rdi

	movq	64(%rsp), %r12       # y

	xorq	%r11, %r11           # j
.L_s2_j:
	cmpq	%rbx, %r11
	jge	.L_s2_j_done

	movsd	(%rdi), %xmm2        # A[j*n + i]
	movsd	(%r12, %r11, 8), %xmm3   # y[j]
	mulsd	%xmm3, %xmm2
	addsd	%xmm2, %xmm6

	# advance rdi += n*8
	movq	0(%rsp), %rax
	salq	$3, %rax
	addq	%rax, %rdi

	incq	%r11
	jmp	.L_s2_j

.L_s2_j_done:
	mulsd	%xmm15, %xmm6        # * beta

	movq	56(%rsp), %r13       # x
	movq	72(%rsp), %r14       # z

	movsd	(%r13, %r10, 8), %xmm0
	addsd	(%r14, %r10, 8), %xmm0
	addsd	%xmm6, %xmm0
	movsd	%xmm0, (%r13, %r10, 8)

	incq	%r10
	jmp	.L_s2_i

.L_s2_done:

	################################################################################
	# Step 3: w = w + alpha * A * x
	# w[i] += alpha * sum_j A[i*n + j] * x[j]
	################################################################################
	movq	0(%rsp), %rbx
	movsd	80(%rsp), %xmm15     # alpha

	xorq	%r10, %r10           # i
.L_s3_i:
	cmpq	%rbx, %r10
	jge	.L_s3_done

	pxor	%xmm6, %xmm6

	# rdi = &A[i*n]
	movq	%r10, %rdi
	imulq	%rbx, %rdi
	salq	$3, %rdi
	addq	8(%rsp), %rdi

	movq	56(%rsp), %r12       # x

	xorq	%r11, %r11           # j
.L_s3_j:
	cmpq	%rbx, %r11
	jge	.L_s3_j_done

	movsd	(%rdi, %r11, 8), %xmm2
	mulsd	(%r12, %r11, 8), %xmm2
	addsd	%xmm2, %xmm6

	incq	%r11
	jmp	.L_s3_j

.L_s3_j_done:
	mulsd	%xmm15, %xmm6

	movq	48(%rsp), %r14       # w
	movsd	(%r14, %r10, 8), %xmm2
	addsd	%xmm6, %xmm2
	movsd	%xmm2, (%r14, %r10, 8)

	incq	%r10
	jmp	.L_s3_i

.L_s3_done:

	addq	$96, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbp
	popq	%rbx
	ret
	.size	gemver, .-gemver

	.section	.note.GNU-stack,"",@progbits
