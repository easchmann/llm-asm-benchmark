	.text
	.globl gemver
	.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# System V calling convention (x86-64 Linux):
#   %rdi = n
#   %rsi = A
#   %rdx = u1
#   %rcx = v1
#   %r8  = u2
#   %r9  = v2
#   %xmm0 = alpha
#   %xmm1 = beta
#   7th arg (w) at 8(%rsp) on entry
#   8th arg (x) at 16(%rsp) on entry
#   9th arg (y) at 24(%rsp) on entry
#  10th arg (z) at 32(%rsp) on entry

# Register allocation:
# %r14 = n
# %r13 = A
# %r12 = u1
# %r11 = v1  (callee-saved)
# %r10 = u2  (callee-saved)
# %rbx = v2  (callee-saved)
# %r15 = w
# %rax = loop counter
# %rcx, %rdx, %r8, %r9, %rsi = temporaries
# %xmm2 = alpha, %xmm3 = beta

# Stack: push 7 callee-saved registers (56 bytes) + subq $8 (8 bytes) = 64 bytes total
# entry_rsp = current_rsp + 64
# w at entry_rsp + 8 = current_rsp + 72
# x at entry_rsp + 16 = current_rsp + 80
# y at entry_rsp + 24 = current_rsp + 88
# z at entry_rsp + 32 = current_rsp + 96

gemver:
	pushq	%rbx
	pushq	%r10
	pushq	%r11
	pushq	%r12
	pushq	%r13
	pushq	%r14
	pushq	%r15
	subq	$8, %rsp		# 56 + 8 = 64 bytes, 64 mod 16 = 0 (aligned)

	# Save argument pointers
	movq	%rdi, %r14		# n
	movq	%rsi, %r13		# A
	movq	%rdx, %r12		# u1
	movq	%rcx, %r11		# v1
	movq	%r8,  %r10		# u2
	movq	%r9,  %rbx		# v2

	# Load w from stack
	movq	72(%rsp), %r15	# w

	# Save alpha and beta in xmm2, xmm3
	movsd	%xmm0, %xmm2	# alpha
	movsd	%xmm1, %xmm3	# beta

	# ============================================
	# Step 1: A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
	# ============================================
	movq	$0, %rax		# i = 0
.Ls1_row:
	cmpq	%r14, %rax
	jge	.Ls1_done

	# Compute base pointer for row i: &A[i*n]
	movq	%rax, %r8
	imulq	%r14, %r8
	shlq	$3, %r8
	addq	%r13, %r8		# r8 = &A[i*n]

	# Load u1[i] and u2[i]
	leaq	(%r12, %rax, 8), %rdx
	movsd	(%rdx), %xmm0	# u1[i]
	leaq	(%r10, %rax, 8), %rdx
	movsd	(%rdx), %xmm1	# u2[i]

	# j loop
	movq	$0, %rcx		# j = 0
.Ls1_col:
	cmpq	%r14, %rcx
	jge	.Ls1_next_row

	# &A[i*n + j] = r8 + j*8
	movsd	(%r8, %rcx, 8), %xmm4	# A[i*n+j]

	# v1[j]
	leaq	(%r11, %rcx, 8), %rdx
	movsd	(%rdx), %xmm5
	mulsd	%xmm0, %xmm5	# u1[i] * v1[j]
	addsd	%xmm5, %xmm4

	# v2[j]
	leaq	(%rbx, %rcx, 8), %rdx
	movsd	(%rdx), %xmm5
	mulsd	%xmm1, %xmm5	# u2[i] * v2[j]
	addsd	%xmm5, %xmm4

	movsd	%xmm4, (%r8, %rcx, 8)	# store back

	addq	$1, %rcx
	jmp	.Ls1_col

.Ls1_next_row:
	addq	$1, %rax
	jmp	.Ls1_row

.Ls1_done:
	# ============================================
	# Step 2: x[i] += beta * sum_j A[j*n+i] * y[j]
	# Done as: for each row j of A: for each col i: x[i] += beta * y[j] * A[j*n+i]
	# ============================================
	movq	$0, %rax		# j = row index
.Ls2_row:
	cmpq	%r14, %rax
	jge	.Ls2_done

	# Row j of A
	movq	%rax, %r8
	imulq	%r14, %r8
	shlq	$3, %r8
	addq	%r13, %r8		# r8 = &A[j*n]

	# Load y[j]
	leaq	88(%rsp), %rdx	# y pointer
	movsd	(%rdx, %rax, 8), %xmm0	# y[j]

	# beta * y[j]
	mulsd	%xmm3, %xmm0	# xmm0 = beta * y[j]

	# Col loop
	movq	$0, %rcx		# i = col index
.Ls2_col:
	cmpq	%r14, %rcx
	jge	.Ls2_next_row

	# x[i] += beta * y[j] * A[j*n + i]
	leaq	80(%rsp), %rdx	# x pointer
	movsd	(%rdx, %rcx, 8), %xmm4	# x[i]
	movsd	(%r8, %rcx, 8), %xmm5	# A[j*n+i]
	mulsd	%xmm0, %xmm5	# beta * y[j] * A[j*n+i]
	addsd	%xmm5, %xmm4
	movsd	%xmm4, (%rdx, %rcx, 8)

	addq	$1, %rcx
	jmp	.Ls2_col

.Ls2_next_row:
	addq	$1, %rax
	jmp	.Ls2_row

.Ls2_done:
	# ============================================
	# Step 3: x[i] += z[i]
	# ============================================
	movq	$0, %rax
.Ls3:
	cmpq	%r14, %rax
	jge	.Ls3_done

	leaq	80(%rsp), %rdx	# x
	leaq	96(%rsp), %rcx	# z
	movsd	(%rdx, %rax, 8), %xmm0
	movsd	(%rcx, %rax, 8), %xmm1
	addsd	%xmm1, %xmm0
	movsd	%xmm0, (%rdx, %rax, 8)

	addq	$1, %rax
	jmp	.Ls3

.Ls3_done:
	# ============================================
	# Step 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
	# ============================================
	movq	$0, %rax		# i
.Ls4_row:
	cmpq	%r14, %rax
	jge	.Ls4_done

	# Row i of A
	movq	%rax, %r8
	imulq	%r14, %r8
	shlq	$3, %r8
	addq	%r13, %r8		# r8 = &A[i*n]

	# Dot product: sum_j A[i*n+j] * x[j]
	movsd	$0.0, %xmm0	# sum = 0.0
	movq	$0, %rcx		# j
.Ls4_dot:
	cmpq	%r14, %rcx
	jge	.Ls4_finish

	movsd	(%r8, %rcx, 8), %xmm4	# A[i*n+j]
	leaq	80(%rsp), %rdx	# x
	movsd	(%rdx, %rcx, 8), %xmm5	# x[j]
	mulsd	%xmm4, %xmm5
	addsd	%xmm5, %xmm0

	addq	$1, %rcx
	jmp	.Ls4_dot

.Ls4_finish:
	# w[i] += alpha * sum
	mulsd	%xmm2, %xmm0	# alpha * sum
	leaq	(%r15, %rax, 8), %rdx
	movsd	(%rdx), %xmm4
	addsd	%xmm0, %xmm4
	movsd	%xmm4, (%rdx)

	addq	$1, %rax
	jmp	.Ls4_row

.Ls4_done:
	# Epilogue
	addq	$64, %rsp
	popq	%r15
	popq	%r14
	popq	%r13
	popq	%r12
	popq	%r11
	popq	%r10
	popq	%rbx
	ret

	.size gemver, .-gemver
