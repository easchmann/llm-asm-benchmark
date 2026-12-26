	.text
	.globl gemver
	.type gemver, @function

# void gemver(long n, double alpha, double beta,
#             double *A, const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV args:
#   rdi = n
#   xmm0 = alpha, xmm1 = beta
#   rsi = A, rdx = u1, rcx = v1, r8 = u2, r9 = v2
#   8(%rsp) = w, 16(%rsp) = x, 24(%rsp) = y, 32(%rsp) = z

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	subq	$128, %rsp

	# Save all arguments to frame-local slots (no callee-saved regs needed
	# since everything is handled with scratch registers + memory).
	movq	%rdi, -8(%rbp)          # n
	movsd	%xmm0, -16(%rbp)        # alpha
	movsd	%xmm1, -24(%rbp)        # beta
	movq	%rsi, -32(%rbp)         # A
	movq	%rdx, -40(%rbp)         # u1
	movq	%rcx, -48(%rbp)         # v1
	movq	%r8,  -56(%rbp)         # u2
	movq	%r9,  -64(%rbp)         # v2
	movq	16(%rbp), %rax
	movq	%rax, -72(%rbp)         # w
	movq	24(%rbp), %rax
	movq	%rax, -80(%rbp)         # x
	movq	32(%rbp), %rax
	movq	%rax, -88(%rbp)         # y
	movq	40(%rbp), %rax
	movq	%rax, -96(%rbp)         # z

	# =====================================================================
	# PASS 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
	# =====================================================================
	xorl	%eax, %eax             # i = 0
	jmp	.Lp1_test

	.p2align 4
.Lp1_i:
	# rsi = &A[i, 0]
	movq	-32(%rbp), %rsi
	movl	%eax, %edi
	imulq	-8(%rbp), %rdi
	leaq	(%rsi, %rdi, 8), %rsi

	movq	-40(%rbp), %rdx
	movsd	(%rdx, %rax, 8), %xmm10     # u1[i]
	movq	-56(%rbp), %rdx
	movsd	(%rdx, %rax, 8), %xmm11     # u2[i]
	vbroadcastsd %xmm10, %ymm8
	vbroadcastsd %xmm11, %ymm9

	movq	-48(%rbp), %rdx         # v1
	movq	-64(%rbp), %rdi         # v2

	movl	-8(%rbp), %ecx
	movl	%ecx, %r8d
	shrl	$2, %r8d               # vec count = n >> 2
	andl	$3, %ecx               # tail = n & 3

	testl	%r8d, %r8d
	jz	.Lp1_tail

	.p2align 4
.Lp1_vec:
	vmovupd	(%rsi), %ymm0
	vmovupd	(%rdx), %ymm1
	vmovupd	(%rdi), %ymm2
	vmulpd	%ymm8, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm0
	vmulpd	%ymm9, %ymm2, %ymm2
	vaddpd	%ymm0, %ymm2, %ymm0
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rsi
	addq	$32, %rdx
	addq	$32, %rdi
	decl	%r8d
	jnz	.Lp1_vec

.Lp1_tail:
	testl	%ecx, %ecx
	jz	.Lp1_next

	.p2align 4
.Lp1_tail_loop:
	movsd	(%rsi), %xmm0
	movsd	(%rdx), %xmm1
	movsd	(%rdi), %xmm2
	mulsd	%xmm10, %xmm1
	mulsd	%xmm11, %xmm2
	addsd	%xmm1, %xmm0
	addsd	%xmm2, %xmm0
	movsd	%xmm0, (%rsi)
	addq	$8, %rsi
	addq	$8, %rdx
	addq	$8, %rdi
	decl	%ecx
	jnz	.Lp1_tail_loop

.Lp1_next:
	incl	%eax
.Lp1_test:
	cmpl	-8(%rbp), %eax
	jl	.Lp1_i

	vzeroupper

	# =====================================================================
	# PASS 2a: x[j] += z[j]
	# =====================================================================
	movq	-80(%rbp), %rsi         # x
	movq	-96(%rbp), %rdx         # z
	movl	-8(%rbp), %ecx
	movl	%ecx, %r8d
	shrl	$2, %r8d
	andl	$3, %ecx

	testl	%r8d, %r8d
	jz	.Lp2a_tail

	.p2align 4
.Lp2a_vec:
	vmovupd	(%rsi), %ymm0
	vaddpd	(%rdx), %ymm0, %ymm0
	vmovupd	%ymm0, (%rsi)
	addq	$32, %rsi
	addq	$32, %rdx
	decl	%r8d
	jnz	.Lp2a_vec

.Lp2a_tail:
	testl	%ecx, %ecx
	jz	.Lp2a_done

	.p2align 4
.Lp2a_scalar:
	movsd	(%rsi), %xmm0
	addsd	(%rdx), %xmm0
	movsd	%xmm0, (%rsi)
	addq	$8, %rsi
	addq	$8, %rdx
	decl	%ecx
	jnz	.Lp2a_scalar

.Lp2a_done:

	# =====================================================================
	# PASS 2b: x[j] += sum_i A[i,j] * (beta * y[i])
	# Traversal: i outer (row-major friendly).
	# =====================================================================
	xorl	%eax, %eax
	jmp	.Lp2b_test

	.p2align 4
.Lp2b_i:
	# rsi = &A[i, 0]
	movq	-32(%rbp), %rsi
	movl	%eax, %edi
	imulq	-8(%rbp), %rdi
	leaq	(%rsi, %rdi, 8), %rsi

	movq	-88(%rbp), %rdx
	movsd	(%rdx, %rax, 8), %xmm10     # y[i]
	movsd	-24(%rbp), %xmm0            # beta
	mulsd	%xmm0, %xmm10               # xmm10 = beta*y[i]
	vbroadcastsd %xmm10, %ymm8

	movq	-80(%rbp), %rdi             # x
	movl	-8(%rbp), %ecx
	movl	%ecx, %r8d
	shrl	$2, %r8d
	andl	$3, %ecx

	testl	%r8d, %r8d
	jz	.Lp2b_tail

	.p2align 4
.Lp2b_vec:
	vmovupd	(%rdi), %ymm0
	vmovupd	(%rsi), %ymm1
	vmulpd	%ymm8, %ymm1, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm0
	vmovupd	%ymm0, (%rdi)
	addq	$32, %rdi
	addq	$32, %rsi
	decl	%r8d
	jnz	.Lp2b_vec

.Lp2b_tail:
	testl	%ecx, %ecx
	jz	.Lp2b_next

	.p2align 4
.Lp2b_scalar:
	movsd	(%rdi), %xmm0
	movsd	(%rsi), %xmm1
	mulsd	%xmm10, %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rdi)
	addq	$8, %rdi
	addq	$8, %rsi
	decl	%ecx
	jnz	.Lp2b_scalar

.Lp2b_next:
	incl	%eax
.Lp2b_test:
	cmpl	-8(%rbp), %eax
	jl	.Lp2b_i

	vzeroupper

	# =====================================================================
	# PASS 3: w[i] += alpha * sum_j A[i,j] * x[j]
	# =====================================================================
	xorl	%eax, %eax
	jmp	.Lp3_test

	.p2align 4
.Lp3_i:
	# rsi = &A[i, 0]
	movq	-32(%rbp), %rsi
	movl	%eax, %edi
	imulq	-8(%rbp), %rdi
	leaq	(%rsi, %rdi, 8), %rsi

	movq	-80(%rbp), %rdx             # x
	movl	-8(%rbp), %ecx
	movl	%ecx, %r8d
	shrl	$2, %r8d
	andl	$3, %ecx

	vpxor	%ymm0, %ymm0, %ymm0

	testl	%r8d, %r8d
	jz	.Lp3_tail

	.p2align 4
.Lp3_vec:
	vmovupd	(%rsi), %ymm1
	vmovupd	(%rdx), %ymm2
	vmulpd	%ymm1, %ymm2, %ymm1
	vaddpd	%ymm0, %ymm1, %ymm0
	addq	$32, %rsi
	addq	$32, %rdx
	decl	%r8d
	jnz	.Lp3_vec

.Lp3_tail:
	# horizontal sum of ymm0 -> scalar xmm0
	vextractf128 $1, %ymm0, %xmm1
	vaddpd	%xmm1, %xmm0, %xmm0
	vunpckhpd %xmm0, %xmm0, %xmm1
	vaddsd	%xmm1, %xmm0, %xmm0

	testl	%ecx, %ecx
	jz	.Lp3_apply

	.p2align 4
.Lp3_scalar:
	movsd	(%rsi), %xmm1
	mulsd	(%rdx), %xmm1
	addsd	%xmm1, %xmm0
	addq	$8, %rsi
	addq	$8, %rdx
	decl	%ecx
	jnz	.Lp3_scalar

.Lp3_apply:
	movsd	-16(%rbp), %xmm1           # alpha
	mulsd	%xmm1, %xmm0
	movq	-72(%rbp), %rsi            # w
	addsd	(%rsi, %rax, 8), %xmm0
	movsd	%xmm0, (%rsi, %rax, 8)

.Lp3_next:
	incl	%eax
.Lp3_test:
	cmpl	-8(%rbp), %eax
	jl	.Lp3_i

	vzeroupper

	leave
	ret

	.size gemver, .-gemver
	.section .note.GNU-stack, "", @progbits
