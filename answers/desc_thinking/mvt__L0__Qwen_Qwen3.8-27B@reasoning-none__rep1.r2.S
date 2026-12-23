	.text
	.globl mvt
	.type mvt, @function

mvt:
	# Function signature:
	# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
	#
	# System V calling convention (x86-64 Linux):
	#   %rdi = n
	#   %rsi = x1
	#   %rdx = x2
	#   %rcx = y_1
	#   %r8  = y_2
	#   %r9  = A
	#
	# Save callee-saved registers we will use
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rsp, %rbp

	# %rdi = n
	# %rsi = x1
	# %rdx = x2
	# %rcx = y_1
	# %r8  = y_2
	# %r9  = A

	# First part: x1[i] += sum_{j=0}^{n-1} A[i*n+j] * y_1[j]
	# For each i, compute dot product of row i of A with y_1, add to x1[i]

	# %rbx = n
	movq    %rdi, %rbx

	# Outer loop: i from 0 to n-1
	movq    $0, %r13          # r13 = i

.Lfirst_outer:
	cmpq    %rbx, %r13
	je      .Lfirst_done

	# Compute address of row i in A: A + i*n*8
	# row_offset = i * n
	movq    %r13, %r14
	imulq   %rbx, %r14        # r14 = i * n
	leaq    (,%r14,8), %r15   # r15 = i * n * 8
	addq    %r9, %r15         # r15 = pointer to start of row i in A

	# Load x1[i]
	movq    %r13, %r14
	sall    $3, %r14          # r14 = i * 8
	addq    %rsi, %r14        # r14 = &x1[i]
	movsd   (%r14), %xmm0     # xmm0 = x1[i]

	# Inner loop: j from 0 to n-1
	movq    $0, %r12          # r12 = j

.Lfirst_inner:
	cmpq    %rbx, %r12
	je      .Lfirst_inner_done

	# Load A[i*n + j]
	movq    %r12, %r14
	sall    $3, %r14          # r14 = j * 8
	addq    %r15, %r14        # r14 = &A[i*n + j]
	movsd   (%r14), %xmm1     # xmm1 = A[i*n + j]

	# Load y_1[j]
	movq    %r12, %r14
	sall    $3, %r14          # r14 = j * 8
	addq    %rcx, %r14        # r14 = &y_1[j]
	movsd   (%r14), %xmm2     # xmm2 = y_1[j]

	# Multiply and add
	mulsd   %xmm2, %xmm1      # xmm1 = A[i*n+j] * y_1[j]
	addsd   %xmm1, %xmm0      # xmm0 += A[i*n+j] * y_1[j]

	# Increment j
	incl    %r12
	jmp     .Lfirst_inner

.Lfirst_inner_done:
	# Store x1[i]
	movq    %r13, %r14
	sall    $3, %r14
	addq    %rsi, %r14
	movsd   %xmm0, (%r14)

	# Increment i
	incl    %r13
	jmp     .Lfirst_outer

.Lfirst_done:
	# Second part: x2[i] += sum_{j=0}^{n-1} A[j*n+i] * y_2[j]
	# For each i, compute dot product of column i of A with y_2, add to x2[i]

	movq    $0, %r13          # r13 = i

.Lsecond_outer:
	cmpq    %rbx, %r13
	je      .Lsecond_done

	# Load x2[i]
	movq    %r13, %r14
	sall    $3, %r14          # r14 = i * 8
	addq    %rdx, %r14        # r14 = &x2[i]
	movsd   (%r14), %xmm0     # xmm0 = x2[i]

	# Inner loop: j from 0 to n-1
	movq    $0, %r12          # r12 = j

.Lsecond_inner:
	cmpq    %rbx, %r12
	je      .Lsecond_inner_done

	# Load A[j*n + i]
	# Compute offset: j*n + i
	movq    %r12, %r14
	imulq   %rbx, %r14        # r14 = j * n
	addq    %r13, %r14        # r14 = j*n + i
	sall    $3, %r14          # r14 = (j*n+i) * 8
	addq    %r9, %r14         # r14 = &A[j*n+i]
	movsd   (%r14), %xmm1     # xmm1 = A[j*n+i]

	# Load y_2[j]
	movq    %r12, %r14
	sall    $3, %r14          # r14 = j * 8
	addq    %r8, %r14         # r14 = &y_2[j]
	movsd   (%r14), %xmm2     # xmm2 = y_2[j]

	# Multiply and add
	mulsd   %xmm2, %xmm1      # xmm1 = A[j*n+i] * y_2[j]
	addsd   %xmm1, %xmm0      # xmm0 += A[j*n+i] * y_2[j]

	# Increment j
	incl    %r12
	jmp     .Lsecond_inner

.Lsecond_inner_done:
	# Store x2[i]
	movq    %r13, %r14
	sall    $3, %r14
	addq    %rdx, %r14
	movsd   %xmm0, (%r14)

	# Increment i
	incl    %r13
	jmp     .Lsecond_outer

.Lsecond_done:
	# Epilogue
	movq    %rbp, %rsp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size mvt, .-mvt
