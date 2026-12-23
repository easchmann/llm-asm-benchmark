	.text
	.globl gemver
	.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V AMD64 calling convention:
#   %rdi = n
#   %xmm0 = alpha
#   %xmm1 = beta
#   %rsi = A
#   %rdx = u1
#   %rcx = v1
#   %r8  = u2
#   %r9  = v2
#   [rsp+8]  = w
#   [rsp+16] = x
#   [rsp+24] = y
#   [rsp+32] = z

gemver:
	# Save callee-saved registers
	pushq	%rbp
	pushq	%rbx
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	pushq	%r10
	pushq	%r11
	movq	%rsp, %rbp
	subq	$16, %rsp

	# Save arguments to local variables
	# n
	movq	%rdi, 0(%rbp)
	# alpha, beta
	movsd	%xmm0, 8(%rbp)
	movsd	%xmm1, 16(%rbp)
	# Pointers: A, u1, v1, u2, v2, w, x, y, z
	movq	%rsi, 24(%rbp)		# A
	movq	%rdx, 32(%rbp)		# u1
	movq	%rcx, 40(%rbp)		# v1
	movq	%r8,  48(%rbp)		# u2
	movq	%r9,  56(%rbp)		# v2
	movq	8(%rbp), %rax		# w (from original stack)
	movq	%rax, 64(%rbp)
	movq	16(%rbp), %rax		# x
	movq	%rax, 72(%rbp)
	movq	24(%rbp), %rax		# y
	movq	%rax, 80(%rbp)
	movq	32(%rbp), %rax		# z
	movq	%rax, 88(%rbp)

	# Register allocation for computation:
	# %r10 = n
	# %r11 = i (outer loop index)
	# %r12 = j (inner loop index)
	# %r13 = base pointer for current row/column access
	# %r14 = temp pointer
	# %r15 = temp pointer
	# %rax, %rbx, %rcx, %rdx, %rsi, %rdi = temps
	# %xmm0-%xmm7 = FP temps

	movq	0(%rbp), %r10		# n

	# ============================================================
	# Step 1: A = A + u1*v1^T + u2*v2^T
	# For each i (row), for each j (col):
	#   A[i*n + j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================================
	movq	$0, %r11
.Lstep1_outer:
	cmpq	%r10, %r11
	jge	.Lstep1_done

	# Load u1[i] and u2[i]
	movq	32(%rbp), %r13		# u1
	movq	48(%rbp), %r14		# u2
	leaq	(%r13,%r11,8), %rax	# &u1[i]
	leaq	(%r14,%r11,8), %rbx	# &u2[i]
	movsd	(%rax), %xmm5		# u1[i]
	movsd	(%rbx), %xmm6		# u2[i]

	# Set up pointer to A[i*n]
	movq	24(%rbp), %r13		# A
	movq	%r10, %rax
	imulq	%r11, %rax
	addq	%r13, %rax			# rax = &A[i*n]

	# Inner loop over j
	movq	$0, %r12
.Lstep1_inner:
	cmpq	%r10, %r12
	jge	.Lstep1_inner_done

	# Load v1[j] and v2[j]
	movq	40(%rbp), %r14		# v1
	movq	56(%rbp), %r15		# v2
	leaq	(%r14,%r12,8), %rbx	# &v1[j]
	leaq	(%r15,%r12,8), %rcx	# &v2[j]
	movsd	(%rbx), %xmm3		# v1[j]
	movsd	(%rcx), %xmm4		# v2[j]

	# Compute u1[i]*v1[j] + u2[i]*v2[j]
	mulsd	%xmm5, %xmm3		# xmm3 = u1[i]*v1[j]
	mulsd	%xmm6, %xmm4		# xmm4 = u2[i]*v2[j]
	addsd	%xmm4, %xmm3		# xmm3 = u1[i]*v1[j] + u2[i]*v2[j]

	# A[i*n+j] += xmm3
	leaq	(%rax,%r12,8), %r15	# &A[i*n+j]
	addsd	(%r15), %xmm3		# xmm3 += A[i*n+j]
	movsd	%xmm3, (%r15)		# store back

	incq	%r12
	jmp	.Lstep1_inner
.Lstep1_inner_done:

	incq	%r11
	jmp	.Lstep1_outer
.Lstep1_done:

	# ============================================================
	# Step 2: x = x + beta*A^T*y + z
	# x[i] += beta * (sum_j A[j*n+i] * y[j]) + z[i]
	# ============================================================
	movsd	16(%rbp), %xmm7		# beta
	movq	$0, %r11
.Lstep2_outer:
	cmpq	%r10, %r11
	jge	.Lstep2_done

	# Compute sum_j A[j*n+i] * y[j]
	movsd	$0.0, %xmm0
	movq	$0, %r12
.Lstep2_inner:
	cmpq	%r10, %r12
	jge	.Lstep2_inner_done

	# A[j*n + i]
	movq	%r10, %rax
	imulq	%r12, %rax
	addq	%r11, %rax
	movq	24(%rbp), %rbx
	addq	%rbx, %rax			# &A[j*n+i]

	# y[j]
	movq	80(%rbp), %rcx		# y
	leaq	(%rcx,%r12,8), %rdx	# &y[j]

	# Product and accumulate
	movsd	(%rax), %xmm1		# A[j*n+i]
	movsd	(%rdx), %xmm2		# y[j]
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	incq	%r12
	jmp	.Lstep2_inner
.Lstep2_inner_done:

	# x[i] += beta * acc + z[i]
	mulsd	%xmm7, %xmm0		# beta * acc
	movq	72(%rbp), %rbx		# x
	leaq	(%rbx,%r11,8), %rax	# &x[i]
	movq	88(%rbp), %rcx		# z
	leaq	(%rcx,%r11,8), %rdx	# &z[i]

	movsd	(%rax), %xmm1		# x[i]
	addsd	%xmm0, %xmm1		# x[i] + beta*acc
	movsd	(%rdx), %xmm2		# z[i]
	addsd	%xmm2, %xmm1		# + z[i]
	movsd	%xmm1, (%rax)		# store x[i]

	incq	%r11
	jmp	.Lstep2_outer
.Lstep2_done:

	# ============================================================
	# Step 3: w = w + alpha*A*x
	# w[i] += alpha * (sum_j A[i*n+j] * x[j])
	# ============================================================
	movsd	8(%rbp), %xmm7		# alpha
	movq	$0, %r11
.Lstep3_outer:
	cmpq	%r10, %r11
	jge	.Lstep3_done

	# Compute sum_j A[i*n+j] * x[j]
	movsd	$0.0, %xmm0
	movq	24(%rbp), %rax
	movq	%r10, %rbx
	imulq	%r11, %rbx
	addq	%rax, %rbx			# rbx = &A[i*n]
	movq	$0, %r12
.Lstep3_inner:
	cmpq	%r10, %r12
	jge	.Lstep3_inner_done

	# A[i*n + j] is at rbx + j*8
	# x[j]
	movq	72(%rbp), %rcx		# x
	leaq	(%rcx,%r12,8), %rdx	# &x[j]

	# Product and accumulate
	leaq	(%rbx,%r12,8), %rax	# &A[i*n+j]
	movsd	(%rax), %xmm1
	movsd	(%rdx), %xmm2
	mulsd	%xmm1, %xmm2
	addsd	%xmm2, %xmm0

	incq	%r12
	jmp	.Lstep3_inner
.Lstep3_inner_done:

	# w[i] += alpha * acc
	mulsd	%xmm7, %xmm0		# alpha * acc
	movq	64(%rbp), %rax		# w
	leaq	(%rax,%r11,8), %rbx	# &w[i]
	movsd	(%rbx), %xmm1		# w[i]
	addsd	%xmm0, %xmm1		# w[i] + alpha*acc
	movsd	%xmm1, (%rbx)		# store w[i]

	incq	%r11
	jmp	.Lstep3_outer
.Lstep3_done:

	# Epilogue
	leave
	ret

	.size gemver, .-gemver
