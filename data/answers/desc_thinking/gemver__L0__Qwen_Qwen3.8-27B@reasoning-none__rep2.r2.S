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
	subq	$16, %rsp		# align to 16-byte boundary and space for saving alpha/beta

	# Save alpha and beta to stack
	movsd	%xmm0, (%rbp)		# save alpha at rbp+0
	movsd	%xmm1, 8(%rbp)		# save beta at rbp+8

	# Load stack arguments into registers
	movq	16(%rbp), %r15		# v2
	movq	24(%rbp), %r11		# w
	movq	32(%rbp), %r8		# x
	movq	40(%rbp), %r9		# y
	movq	48(%rbp), %rcx		# z

	# Save other arguments to callee-saved registers
	movq	%rdi, %rbx		# n
	movq	%rdx, %r12		# A
	movq	%rcx, %r13		# u1
	movq	%r8, %r14		# v1
	movq	%r9, %r10		# u2
	# r15 = v2, r11 = w, r8 = x, r9 = y, rcx = z (already set above)

	# Check if n > 0
	cmpq	$0, %rbx
	jle	.Ldone

	# ========== Step 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j] ==========
	movq	$0, %rdi
.Lstep1_i:
	cmpq	%rbx, %rdi
	jge	.Lstep2
	# i = rdi
	movsd	(%r13, %rdi, 8), %xmm2		# u1[i]
	movsd	(%r10, %rdi, 8), %xmm3		# u2[i]
	movq	$0, %rsi
.Lstep1_j:
	cmpq	%rbx, %rsi
	jge	.Lstep1_i_next
	# j = rsi
	# Compute index = i*n + j
	movq	%rbx, %r11
	imulq	%rdi, %r11			# i * n
	addq	%rsi, %r11			# + j
	# &A[i*n+j]
	leaq	(%r12, %r11, 8), %r11
	# Load A[i*n+j]
	movsd	(%r11), %xmm4
	# Load v1[j] and v2[j]
	movsd	(%r14, %rsi, 8), %xmm5		# v1[j]
	movsd	(%r15, %rsi, 8), %xmm6		# v2[j]
	# Compute u1[i]*v1[j] + u2[i]*v2[j]
	mulsd	%xmm5, %xmm2		# u1[i] * v1[j]
	mulsd	%xmm6, %xmm3		# u2[i] * v2[j]
	addsd	%xmm3, %xmm2		# sum of two products
	addsd	%xmm2, %xmm4		# A + sum
	movsd	%xmm4, (%r11)		# store back
	addq	$1, %rsi
	jmp	.Lstep1_j
.Lstep1_i_next:
	addq	$1, %rdi
	jmp	.Lstep1_i

	# ========== Step 2: x[i] += beta * sum_j A[j*n+i] * y[j] ==========
	movq	$0, %rdi
.Lstep2_i:
	cmpq	%rbx, %rdi
	jge	.Lstep3
	# i = rdi
	movsd	(%r8, %rdi, 8), %xmm0		# x[i]
	movsd	$0.0, %xmm1			# accumulator
	movq	$0, %rsi
.Lstep2_j:
	cmpq	%rbx, %rsi
	jge	.Lstep2_i_done
	# j = rsi
	# Compute index = j*n + i
	movq	%rbx, %r11
	imulq	%rsi, %r11			# j * n
	addq	%rdi, %r11			# + i
	leaq	(%r12, %r11, 8), %r11	# &A[j*n+i]
	movsd	(%r11), %xmm2		# A[j*n+i]
	movsd	(%r9, %rsi, 8), %xmm3		# y[j]
	mulsd	%xmm3, %xmm2		# A[j*n+i] * y[j]
	addsd	%xmm2, %xmm1		# accumulate
	addq	$1, %rsi
	jmp	.Lstep2_j
.Lstep2_i_done:
	# x[i] += beta * accumulator
	movsd	8(%rbp), %xmm4		# load beta
	mulsd	%xmm1, %xmm4		# beta * acc
	addsd	%xmm4, %xmm0		# x[i] + beta * acc
	movsd	%xmm0, (%r8, %rdi, 8)	# store x[i]
	addq	$1, %rdi
	jmp	.Lstep2_i

	# ========== Step 3: x[i] += z[i] ==========
	movq	$0, %rdi
.Lstep3_i:
	cmpq	%rbx, %rdi
	jge	.Lstep4
	# i = rdi
	movsd	(%r8, %rdi, 8), %xmm0		# x[i]
	movsd	(%rcx, %rdi, 8), %xmm1		# z[i]
	addsd	%xmm1, %xmm0		# x[i] + z[i]
	movsd	%xmm0, (%r8, %rdi, 8)	# store x[i]
	addq	$1, %rdi
	jmp	.Lstep3_i

	# ========== Step 4: w[i] += alpha * sum_j A[i*n+j] * x[j] ==========
	movq	$0, %rdi
.Lstep4_i:
	cmpq	%rbx, %rdi
	jge	.Ldone
	# i = rdi
	movsd	(%r11, %rdi, 8), %xmm0		# w[i]
	movsd	$0.0, %xmm1			# accumulator
	movq	$0, %rsi
.Lstep4_j:
	cmpq	%rbx, %rsi
	jge	.Lstep4_i_done
	# j = rsi
	# Compute index = i*n + j
	movq	%rbx, %r12
	imulq	%rdi, %r12			# i * n
	addq	%rsi, %r12			# + j
	leaq	(%r12, %r12, 0), %r12	# this is wrong, let me fix
	# Actually: leaq	(%r12_base, ...) - I need to use r12 for A pointer
	# Let me use a different register. I'll use %rax for the index calculation.
	
	# Redo: Compute A[i*n + j]
	movq	%rbx, %rax
	imulq	%rdi, %rax			# i * n
	addq	%rsi, %rax			# + j
	leaq	(%r12, %rax, 8), %rax	# &A[i*n+j]
	movsd	(%rax), %xmm2		# A[i*n+j]
	movsd	(%r8, %rsi, 8), %xmm3		# x[j]
	mulsd	%xmm3, %xmm2		# A[i*n+j] * x[j]
	addsd	%xmm2, %xmm1		# accumulate
	addq	$1, %rsi
	jmp	.Lstep4_j
.Lstep4_i_done:
	# w[i] += alpha * accumulator
	movsd	(%rbp), %xmm4		# load alpha
	mulsd	%xmm1, %xmm4		# alpha * acc
	addsd	%xmm4, %xmm0		# w[i] + alpha * acc
	movsd	%xmm0, (%r11, %rdi, 8)	# store w[i]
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
