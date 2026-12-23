	.text
	.globl gemver
	.type gemver, @function
	.align 16

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V calling convention for x86-64:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = A
#   rcx = u1
#   r8  = v1
#   r9  = u2
#   [rsp+8]  = v2
#   [rsp+16] = w
#   [rsp+24] = x
#   [rsp+32] = y
#   [rsp+40] = z

gemver:
	pushq	%rbp
	movq	%rsp, %rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	subq	$16, %rsp

	# Save floating point arguments to stack (since we need them later)
	movsd	%xmm0, 16(%rbp)		# alpha
	movsd	%xmm1, 24(%rbp)		# beta

	# Save integer arguments to callee-saved registers
	movq	%rdi, %rbx		# n
	movq	%rdx, %r12		# A
	movq	%rcx, %r13		# u1
	movq	%r8, %r14		# v1
	movq	%r9, %r10		# u2

	# Load stack arguments
	movq	8(%rbp), %r15		# v2
	movq	16(%rbp), %r11		# w
	# x at 24(%rbp), y at 32(%rbp), z at 40(%rbp)

	cmpq	$0, %rbx
	jle	.Ldone

	# ========== Step 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] ==========
	movq	$0, %rdi
.Lstep1_i:
	cmpq	%rbx, %rdi
	jge	.Lstep2_start
	movsd	(%r13, %rdi, 8), %xmm2		# u1[i]
	movsd	(%r10, %rdi, 8), %xmm3		# u2[i]
	movq	$0, %rsi
.Lstep1_j:
	cmpq	%rbx, %rsi
	jge	.Lstep1_i_next
	movq	%rbx, %rax
	imulq	%rdi, %rax			# i * n
	addq	%rsi, %rax			# + j
	leaq	(%r12, %rax, 8), %rax		# &A[i*n+j]
	movsd	(%rax), %xmm4			# A[i*n+j]
	movsd	(%r14, %rsi, 8), %xmm5		# v1[j]
	movsd	(%r15, %rsi, 8), %xmm6		# v2[j]
	mulsd	%xmm5, %xmm2			# u1[i] * v1[j]
	mulsd	%xmm6, %xmm3			# u2[i] * v2[j]
	addsd	%xmm3, %xmm2			# sum
	addsd	%xmm2, %xmm4			# A + sum
	movsd	%xmm4, (%rax)			# store back
	addq	$1, %rsi
	jmp	.Lstep1_j
.Lstep1_i_next:
	addq	$1, %rdi
	jmp	.Lstep1_i

.Lstep2_start:
	# ========== Step 2: x[i] += beta * sum_j A[j*n+i] * y[j] ==========
	movq	$0, %rdi
.Lstep2_i:
	cmpq	%rbx, %rdi
	jge	.Lstep3_start
	movq	24(%rbp), %rax			# x ptr
	movsd	(%rax, %rdi, 8), %xmm0		# x[i]
	pxor	%xmm1, %xmm1			# acc = 0.0
	movq	$0, %rsi
.Lstep2_j:
	cmpq	%rbx, %rsi
	jge	.Lstep2_i_done
	movq	%rbx, %rax
	imulq	%rsi, %rax			# j * n
	addq	%rdi, %rax			# + i
	leaq	(%r12, %rax, 8), %rax		# &A[j*n+i]
	movsd	(%rax), %xmm2			# A[j*n+i]
	movq	32(%rbp), %rax			# y ptr
	movsd	(%rax, %rsi, 8), %xmm3		# y[j]
	mulsd	%xmm3, %xmm2			# A[j*n+i] * y[j]
	addsd	%xmm2, %xmm1			# accumulate
	addq	$1, %rsi
	jmp	.Lstep2_j
.Lstep2_i_done:
	movsd	24(%rbp), %xmm4			# beta
	mulsd	%xmm1, %xmm4			# beta * acc
	addsd	%xmm4, %xmm0			# x[i] + beta*acc
	movq	24(%rbp), %rax			# x ptr
	movsd	%xmm0, (%rax, %rdi, 8)		# store x[i]
	addq	$1, %rdi
	jmp	.Lstep2_i

.Lstep3_start:
	# ========== Step 3: x[i] += z[i] ==========
	movq	$0, %rdi
.Lstep3_i:
	cmpq	%rbx, %rdi
	jge	.Lstep4_start
	movq	24(%rbp), %rax			# x ptr
	movsd	(%rax, %rdi, 8), %xmm0		# x[i]
	movq	40(%rbp), %rcx			# z ptr
	movsd	(%rcx, %rdi, 8), %xmm1		# z[i]
	addsd	%xmm1, %xmm0			# x[i] + z[i]
	movsd	%xmm0, (%rax, %rdi, 8)		# store x[i]
	addq	$1, %rdi
	jmp	.Lstep3_i

.Lstep4_start:
	# ========== Step 4: w[i] += alpha * sum_j A[i*n+j] * x[j] ==========
	movq	$0, %rdi
.Lstep4_i:
	cmpq	%rbx, %rdi
	jge	.Ldone
	movq	16(%rbp), %rax			# w ptr
	movsd	(%rax, %rdi, 8), %xmm0		# w[i]
	pxor	%xmm1, %xmm1			# acc = 0.0
	movq	$0, %rsi
.Lstep4_j:
	cmpq	%rbx, %rsi
	jge	.Lstep4_i_done
	movq	%rbx, %rax
	imulq	%rdi, %rax			# i * n
	addq	%rsi, %rax			# + j
	leaq	(%r12, %rax, 8), %rax		# &A[i*n+j]
	movsd	(%rax), %xmm2			# A[i*n+j]
	movq	24(%rbp), %rcx			# x ptr
	movsd	(%rcx, %rsi, 8), %xmm3		# x[j]
	mulsd	%xmm3, %xmm2			# A[i*n+j] * x[j]
	addsd	%xmm2, %xmm1			# accumulate
	addq	$1, %rsi
	jmp	.Lstep4_j
.Lstep4_i_done:
	movsd	16(%rbp), %xmm4			# alpha
	mulsd	%xmm1, %xmm4			# alpha * acc
	addsd	%xmm4, %xmm0			# w[i] + alpha*acc
	movq	16(%rbp), %rax			# w ptr
	movsd	%xmm0, (%rax, %rdi, 8)		# store w[i]
	addq	$1, %rdi
	jmp	.Lstep4_i

.Ldone:
	addq	$16, %rsp
	popq	%r11
	popq	%r10
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%rbx
	popq	%rbp
	ret

	.size gemver, .-gemver
