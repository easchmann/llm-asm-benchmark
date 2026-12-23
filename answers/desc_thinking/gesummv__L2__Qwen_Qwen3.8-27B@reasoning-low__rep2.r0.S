	.globl	gesummv
	.text
	.type	gesummv, @function

gesummv:
	# System V AMD64 calling convention:
	# %rdi = n, %xmm0 = alpha, %xmm1 = beta
	# %rsi = A, %rdx = B, %rcx = tmp, %r8 = x, %r9 = y

	push	%rbp
	push	%r12
	push	%r13
	push	%r14
	push	%r15
	sub	$16, %rsp

	movsd	%xmm0, 0(%rsp)		# save alpha
	movsd	%xmm1, 8(%rsp)		# save beta

	mov	%rdi, %r12		# r12 = n
	mov	%rsi, %r13		# r13 = A
	mov	%rdx, %r14		# r14 = B
	mov	%rcx, %r15		# r15 = tmp
	mov	%r8, %rdi		# rdi = x
	mov	%r9, %rsi		# rsi = y

	# ===================== Phase 1: tmp = A * x =====================
	xor	%r8, %r8		# r8 = i (row index)

.Lp1_main:
	# Check if at least 4 rows remain
	mov	%r12, %r10
	sub	%r8, %r10
	cmp	$4, %r10
	jb	.Lp1_tail

	# Set up 4 row pointers
	mov	%r8, %r10
	imul	%r12, %r10		# r10 = i * n
	lea	(%r13, %r10, 8), %rax	# rax = &A[i][0]
	lea	(%rax, %r12, 8), %rbx	# rbx = &A[i+1][0]
	lea	(%rbx, %r12, 8), %rcx	# rcx = &A[i+2][0]
	lea	(%rcx, %r12, 8), %rdx	# rdx = &A[i+3][0]

	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7

	xor	%r9, %r9		# r9 = j

.Lp1_inner:
	# Check if at least 4 columns remain
	mov	%r12, %r10
	sub	%r9, %r10
	cmp	$4, %r10
	jb	.Lp1_t4

	vmovupd	(%rdi, %r9, 8), %ymm0
	vmulupd	(%rax, %r9, 8), %ymm0, %ymm1
	vaddupd	%ymm1, %ymm4, %ymm4
	vmulupd	(%rbx, %r9, 8), %ymm0, %ymm1
	vaddupd	%ymm1, %ymm5, %ymm5
	vmulupd	(%rcx, %r9, 8), %ymm0, %ymm1
	vaddupd	%ymm1, %ymm6, %ymm6
	vmulupd	(%rdx, %r9, 8), %ymm0, %ymm1
	vaddupd	%ymm1, %ymm7, %ymm7
	add	$4, %r9
	jmp	.Lp1_inner

.Lp1_t4:
	# Scalar tail: 0-3 remaining elements
	cmp	%r12, %r9
	je	.Lp1_reduce
	movsd	(%rdi, %r9, 8), %xmm0
	mulsd	(%rax, %r9, 8), %xmm0
	addsd	%xmm0, %xmm4
	mulsd	(%rbx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm5
	mulsd	(%rcx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm6
	mulsd	(%rdx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm7
	add	$1, %r9
	cmp	%r12, %r9
	je	.Lp1_reduce
	movsd	(%rdi, %r9, 8), %xmm0
	mulsd	(%rax, %r9, 8), %xmm0
	addsd	%xmm0, %xmm4
	mulsd	(%rbx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm5
	mulsd	(%rcx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm6
	mulsd	(%rdx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm7
	add	$1, %r9
	cmp	%r12, %r9
	je	.Lp1_reduce
	movsd	(%rdi, %r9, 8), %xmm0
	mulsd	(%rax, %r9, 8), %xmm0
	addsd	%xmm0, %xmm4
	mulsd	(%rbx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm5
	mulsd	(%rcx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm6
	mulsd	(%rdx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm7

.Lp1_reduce:
	# Reduce ymm4 → scalar, store tmp[i]
	vpshufd	$0x4E, %ymm4, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovlpd	%ymm4, %xmm2
	vmovhpd	%ymm4, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	%xmm2, (%r15, %r8, 8)

	# Reduce ymm5 → tmp[i+1]
	vpshufd	$0x4E, %ymm5, %ymm2
	vaddpd	%ymm2, %ymm5, %ymm5
	vmovlpd	%ymm5, %xmm2
	vmovhpd	%ymm5, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	%xmm2, 8(%r15, %r8, 8)

	# Reduce ymm6 → tmp[i+2]
	vpshufd	$0x4E, %ymm6, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vmovlpd	%ymm6, %xmm2
	vmovhpd	%ymm6, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	%xmm2, 16(%r15, %r8, 8)

	# Reduce ymm7 → tmp[i+3]
	vpshufd	$0x4E, %ymm7, %ymm2
	vaddpd	%ymm2, %ymm7, %ymm7
	vmovlpd	%ymm7, %xmm2
	vmovhpd	%ymm7, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	%xmm2, 24(%r15, %r8, 8)

	add	$4, %r8
	jmp	.Lp1_main

.Lp1_tail:
	# Handle remaining 1-3 rows (one at a time)
	cmp	%r12, %r8
	je	.Lphase2

	mov	%r8, %r10
	imul	%r12, %r10
	lea	(%r13, %r10, 8), %rax

	vxorpd	%ymm4, %ymm4, %ymm4
	xor	%r9, %r9

.Lp1_s_inner:
	mov	%r12, %r10
	sub	%r9, %r10
	cmp	$4, %r10
	jb	.Lp1_s_t4
	vmovupd	(%rdi, %r9, 8), %ymm0
	vmulupd	(%rax, %r9, 8), %ymm0, %ymm1
	vaddupd	%ymm1, %ymm4, %ymm4
	add	$4, %r9
	jmp	.Lp1_s_inner

.Lp1_s_t4:
	cmp	%r12, %r9
	je	.Lp1_s_reduce
	movsd	(%rdi, %r9, 8), %xmm0
	mulsd	(%rax, %r9, 8), %xmm0
	addsd	%xmm0, %xmm4
	add	$1, %r9
	cmp	%r12, %r9
	je	.Lp1_s_reduce
	movsd	(%rdi, %r9, 8), %xmm0
	mulsd	(%rax, %r9, 8), %xmm0
	addsd	%xmm0, %xmm4
	add	$1, %r9
	cmp	%r12, %r9
	je	.Lp1_s_reduce
	movsd	(%rdi, %r9, 8), %xmm0
	mulsd	(%rax, %r9, 8), %xmm0
	addsd	%xmm0, %xmm4

.Lp1_s_reduce:
	vpshufd	$0x4E, %ymm4, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovlpd	%ymm4, %xmm2
	vmovhpd	%ymm4, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	%xmm2, (%r15, %r8, 8)
	add	$1, %r8
	jmp	.Lp1_tail

	# ============ Phase 2: y = alpha*tmp + beta*(B*x) ============
.Lphase2:
	xor	%r8, %r8

.Lp2_main:
	mov	%r12, %r10
	sub	%r8, %r10
	cmp	$4, %r10
	jb	.Lp2_tail

	# Set up 4 row pointers for B
	mov	%r8, %r10
	imul	%r12, %r10
	lea	(%r14, %r10, 8), %rax
	lea	(%rax, %r12, 8), %rbx
	lea	(%rbx, %r12, 8), %rcx
	lea	(%rcx, %r12, 8), %rdx

	vxorpd	%ymm4, %ymm4, %ymm4
	vxorpd	%ymm5, %ymm5, %ymm5
	vxorpd	%ymm6, %ymm6, %ymm6
	vxorpd	%ymm7, %ymm7, %ymm7

	xor	%r9, %r9

.Lp2_inner:
	mov	%r12, %r10
	sub	%r9, %r10
	cmp	$4, %r10
	jb	.Lp2_t4

	vmovupd	(%rdi, %r9, 8), %ymm0
	vmulupd	(%rax, %r9, 8), %ymm0, %ymm1
	vaddupd	%ymm1, %ymm4, %ymm4
	vmulupd	(%rbx, %r9, 8), %ymm0, %ymm1
	vaddupd	%ymm1, %ymm5, %ymm5
	vmulupd	(%rcx, %r9, 8), %ymm0, %ymm1
	vaddupd	%ymm1, %ymm6, %ymm6
	vmulupd	(%rdx, %r9, 8), %ymm0, %ymm1
	vaddupd	%ymm1, %ymm7, %ymm7
	add	$4, %r9
	jmp	.Lp2_inner

.Lp2_t4:
	cmp	%r12, %r9
	je	.Lp2_combine
	movsd	(%rdi, %r9, 8), %xmm0
	mulsd	(%rax, %r9, 8), %xmm0
	addsd	%xmm0, %xmm4
	mulsd	(%rbx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm5
	mulsd	(%rcx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm6
	mulsd	(%rdx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm7
	add	$1, %r9
	cmp	%r12, %r9
	je	.Lp2_combine
	movsd	(%rdi, %r9, 8), %xmm0
	mulsd	(%rax, %r9, 8), %xmm0
	addsd	%xmm0, %xmm4
	mulsd	(%rbx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm5
	mulsd	(%rcx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm6
	mulsd	(%rdx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm7
	add	$1, %r9
	cmp	%r12, %r9
	je	.Lp2_combine
	movsd	(%rdi, %r9, 8), %xmm0
	mulsd	(%rax, %r9, 8), %xmm0
	addsd	%xmm0, %xmm4
	mulsd	(%rbx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm5
	mulsd	(%rcx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm6
	mulsd	(%rdx, %r9, 8), %xmm0
	addsd	%xmm0, %xmm7

.Lp2_combine:
	# Load alpha, beta
	movsd	0(%rsp), %xmm0		# alpha
	movsd	8(%rsp), %xmm1		# beta

	# y[i] = alpha * tmp[i] + beta * (B[i]·x)
	vpshufd	$0x4E, %ymm4, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovlpd	%ymm4, %xmm2
	vmovhpd	%ymm4, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2	# xmm2 = B[i]·x
	movsd	(%r15, %r8, 8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3	# xmm3 = alpha*tmp[i]
	vmulsd	%xmm1, %xmm2, %xmm2	# xmm2 = beta*(B[i]·x)
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	%xmm2, (%rsi, %r8, 8)

	# y[i+1]
	vpshufd	$0x4E, %ymm5, %ymm2
	vaddpd	%ymm2, %ymm5, %ymm5
	vmovlpd	%ymm5, %xmm2
	vmovhpd	%ymm5, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	8(%r15, %r8, 8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	%xmm2, 8(%rsi, %r8, 8)

	# y[i+2]
	vpshufd	$0x4E, %ymm6, %ymm2
	vaddpd	%ymm2, %ymm6, %ymm6
	vmovlpd	%ymm6, %xmm2
	vmovhpd	%ymm6, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	16(%r15, %r8, 8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	%xmm2, 16(%rsi, %r8, 8)

	# y[i+3]
	vpshufd	$0x4E, %ymm7, %ymm2
	vaddpd	%ymm2, %ymm7, %ymm7
	vmovlpd	%ymm7, %xmm2
	vmovhpd	%ymm7, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	24(%r15, %r8, 8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	%xmm2, 24(%rsi, %r8, 8)

	add	$4, %r8
	jmp	.Lp2_main

.Lp2_tail:
	cmp	%r12, %r8
	je	.Ldone

	# Single remaining row
	mov	%r8, %r10
	imul	%r12, %r10
	lea	(%r14, %r10, 8), %rax

	vxorpd	%ymm4, %ymm4, %ymm4
	xor	%r9, %r9

.Lp2_s_inner:
	mov	%r12, %r10
	sub	%r9, %r10
	cmp	$4, %r10
	jb	.Lp2_s_t4
	vmovupd	(%rdi, %r9, 8), %ymm0
	vmulupd	(%rax, %r9, 8), %ymm0, %ymm1
	vaddupd	%ymm1, %ymm4, %ymm4
	add	$4, %r9
	jmp	.Lp2_s_inner

.Lp2_s_t4:
	cmp	%r12, %r9
	je	.Lp2_s_combine
	movsd	(%rdi, %r9, 8), %xmm0
	mulsd	(%rax, %r9, 8), %xmm0
	addsd	%xmm0, %xmm4
	add	$1, %r9
	cmp	%r12, %r9
	je	.Lp2_s_combine
	movsd	(%rdi, %r9, 8), %xmm0
	mulsd	(%rax, %r9, 8), %xmm0
	addsd	%xmm0, %xmm4
	add	$1, %r9
	cmp	%r12, %r9
	je	.Lp2_s_combine
	movsd	(%rdi, %r9, 8), %xmm0
	mulsd	(%rax, %r9, 8), %xmm0
	addsd	%xmm0, %xmm4

.Lp2_s_combine:
	movsd	0(%rsp), %xmm0		# alpha
	movsd	8(%rsp), %xmm1		# beta

	vpshufd	$0x4E, %ymm4, %ymm2
	vaddpd	%ymm2, %ymm4, %ymm4
	vmovlpd	%ymm4, %xmm2
	vmovhpd	%ymm4, %xmm3
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	(%r15, %r8, 8), %xmm3
	vmulsd	%xmm0, %xmm3, %xmm3
	vmulsd	%xmm1, %xmm2, %xmm2
	vaddsd	%xmm3, %xmm2, %xmm2
	movsd	%xmm2, (%rsi, %r8, 8)

.Ldone:
	add	$16, %rsp
	pop	%r15
	pop	%r14
	pop	%r13
	pop	%r12
	pop	%rbp
	ret

	.size	gesummv, .-gesummv
