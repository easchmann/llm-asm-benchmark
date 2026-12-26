	.text
	.globl gemver
	.type gemver, @function
	.p2align 4

gemver:
	# Prologue
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$48, %rsp

	# Map arguments
	movq	%rdi, %r12		# n
	movq	%rsi, %r13		# A
	movq	%rdx, %r14		# u1
	movq	%rcx, %r15		# v1
	movq	%r8, %rbx		# u2
	movq	%r9, -8(%rbp)		# v2
	movq	16(%rbp), %r10		# w
	movq	24(%rbp), %r9		# x
	movq	32(%rbp), %r8		# y
	movq	40(%rbp), %rdx		# z

	vmovsd	%xmm0, -16(%rbp)	# alpha
	vmovsd	%xmm1, -24(%rbp)	# beta

	# Allocate t on stack
	movq	%r12, %rax
	imulq	$8, %rax
	addq	$15, %rax
	andq	$-16, %rax
	subq	%rax, %rsp
	movq	%rsp, %r11		# t base

	# ============================================================
	# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================================
	movq	$0, %rax
.Ls1_loop:
	cmpq	%r12, %rax
	jge	.Lstep1_done

	# Compute A row pointer
	movq	%r12, %rcx
	imulq	%rax, %rcx
	shlq	$3, %rcx
	addq	%r13, %rcx		# rcx = A + i*n*8

	vbroadcastsd	(%r14, %rax, 8), %ymm0
	vbroadcastsd	(%rbx, %rax, 8), %ymm1

	movq	$0, %r10		# j
.Ls1_inner:
	movq	%r10, %rsi
	addq	$3, %rsi
	cmpq	%r12, %rsi
	jge	.Ls1_tail

	vmovupd	(%rcx, %r10, 8), %ymm2
	vmovupd	(%r15, %r10, 8), %ymm3
	vmovupd	-8(%rbp, %r10, 8), %ymm4

	vmulpd	%ymm0, %ymm3, %ymm5
	vmulpd	%ymm1, %ymm4, %ymm6
	vaddpd	%ymm5, %ymm6, %ymm7
	vaddpd	%ymm2, %ymm7, %ymm2
	vmovupd	%ymm2, (%rcx, %r10, 8)

	addq	$4, %r10
	jmp	.Ls1_inner

.Ls1_tail:
	cmpq	%r12, %r10
	jge	.Ls1_next_i

	vmovsd	(%rcx, %r10, 8), %xmm2
	vmovsd	(%r15, %r10, 8), %xmm3
	vmovsd	-8(%rbp, %r10, 8), %xmm4
	vmulsd	%xmm0, %xmm3, %xmm5
	vmulsd	%xmm1, %xmm4, %xmm6
	vaddsd	%xmm5, %xmm6, %xmm7
	vaddsd	%xmm2, %xmm7, %xmm2
	vmovsd	%xmm2, (%rcx, %r10, 8)

	addq	$1, %r10
	jmp	.Ls1_tail

.Ls1_next_i:
	addq	$1, %rax
	jmp	.Ls1_loop

.Lstep1_done:
	# ============================================================
	# Step 2: t = A^T * y, then x += beta*t + z
	# ============================================================

	# Initialize t to zero (vectorized)
	vorpd	%ymm0, %ymm0, %ymm0
	movq	$0, %rcx
.Ls2_init:
	movq	%rcx, %rax
	addq	$3, %rax
	cmpq	%r12, %rax
	jge	.Ls2_init_tail
	vmovupd	%ymm0, (%r11, %rcx, 8)
	addq	$4, %rcx
	jmp	.Ls2_init
.Ls2_init_tail:
	cmpq	%r12, %rcx
	jge	.Ls2_init_done
	vmovsd	%xmm0, (%r11, %rcx, 8)
	addq	$1, %rcx
	jmp	.Ls2_init_tail
.Ls2_init_done:

	# Compute t = A^T * y
	movq	$0, %rax		# j
.Ls2_compute_loop:
	cmpq	%r12, %rax
	jge	.Ls2_compute_done

	vbroadcastsd	(%r8, %rax, 8), %ymm0

	movq	%r12, %rcx
	imulq	%rax, %rcx
	shlq	$3, %rcx
	addq	%r13, %rcx		# A row base for row j

	movq	$0, %r10		# i
.Ls2_inner:
	movq	%r10, %rsi
	addq	$3, %rsi
	cmpq	%r12, %rsi
	jge	.Ls2_inner_tail

	vmovupd	(%rcx, %r10, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%r11, %r10, 8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	%ymm2, (%r11, %r10, 8)

	addq	$4, %r10
	jmp	.Ls2_inner

.Ls2_inner_tail:
	cmpq	%r12, %r10
	jge	.Ls2_next_j

	vmovsd	(%rcx, %r10, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%r11, %r10, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	%xmm2, (%r11, %r10, 8)

	addq	$1, %r10
	jmp	.Ls2_inner_tail

.Ls2_next_j:
	addq	$1, %rax
	jmp	.Ls2_compute_loop

.Ls2_compute_done:

	# x += beta * t + z
	vbroadcastsd	-24(%rbp), %ymm0	# beta
	movq	$0, %rcx
.Ls2_update_x:
	movq	%rcx, %rax
	addq	$3, %rax
	cmpq	%r12, %rax
	jge	.Ls2_update_x_tail

	vmovupd	(%r11, %rcx, 8), %ymm1
	vmulpd	%ymm0, %ymm1, %ymm1
	vmovupd	(%rdx, %rcx, 8), %ymm2
	vaddpd	%ymm1, %ymm2, %ymm2
	vmovupd	(%r9, %rcx, 8), %ymm3
	vaddpd	%ymm2, %ymm3, %ymm3
	vmovupd	%ymm3, (%r9, %rcx, 8)

	addq	$4, %rcx
	jmp	.Ls2_update_x

.Ls2_update_x_tail:
	cmpq	%r12, %rcx
	jge	.Lstep2_done

	vmovsd	(%r11, %rcx, 8), %xmm1
	vmulsd	%xmm0, %xmm1, %xmm1
	vmovsd	(%rdx, %rcx, 8), %xmm2
	vaddsd	%xmm1, %xmm2, %xmm2
	vmovsd	(%r9, %rcx, 8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r9, %rcx, 8)

	addq	$1, %rcx
	jmp	.Ls2_update_x_tail

.Lstep2_done:

	# ============================================================
	# Step 3: w += alpha * (A * x)
	# ============================================================
	vbroadcastsd	-16(%rbp), %ymm0	# alpha
	movq	$0, %rax		# i
.Ls3_loop:
	cmpq	%r12, %rax
	jge	.Lstep3_done

	vorpd	%ymm1, %ymm1, %ymm1	# dot = 0

	movq	%r12, %rcx
	imulq	%rax, %rcx
	shlq	$3, %rcx
	addq	%r13, %rcx		# A row base

	movq	$0, %r10		# j
.Ls3_inner:
	movq	%r10, %rsi
	addq	$3, %rsi
	cmpq	%r12, %rsi
	jge	.Ls3_inner_tail

	vmovupd	(%rcx, %r10, 8), %ymm2
	vmovupd	(%r9, %r10, 8), %ymm3

	vmulpd	%ymm2, %ymm3, %ymm4
	vaddpd	%ymm1, %ymm4, %ymm1

	addq	$4, %r10
	jmp	.Ls3_inner

.Ls3_inner_tail:
	cmpq	%r12, %r10
	jge	.Ls3_dot_done

	vmovsd	(%rcx, %r10, 8), %xmm2
	vmovsd	(%r9, %r10, 8), %xmm3
	vmulsd	%xmm2, %xmm3, %xmm4
	vaddsd	%xmm1, %xmm4, %xmm1

	addq	$1, %r10
	jmp	.Ls3_inner_tail

.Ls3_dot_done:
	# Reduce ymm1 to scalar
	vextractf128	$1, %ymm1, %xmm2
	vaddpd	%xmm1, %xmm2, %xmm1
	vhaddpd	%xmm1, %xmm1, %xmm1

	# w[i] += alpha * dot
	vmulsd	%xmm0, %xmm1, %xmm2
	vmovsd	(%r10, %rax, 8), %xmm3
	vaddsd	%xmm2, %xmm3, %xmm3
	vmovsd	%xmm3, (%r10, %rax, 8)

	addq	$1, %rax
	jmp	.Ls3_loop

.Lstep3_done:

	# Epilogue
	leaq	-16(%rbp), %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret
	.size gemver, .-gemver
