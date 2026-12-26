	.section .text
	.globl mvt
	.type mvt, @function

mvt:
	# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
	# System V calling convention:
	#   rdi = n
	#   rsi = x1
	#   rdx = x2
	#   rcx = y_1
	#   r8  = y_2
	#   r9  = A

	# We need to compute:
	# x1 = x1 + A * y_1
	# x2 = x2 + A^T * y_2

	# Let's use the following approach:
	# For i in 0..n-1:
	#   x1[i] += sum_{j=0}^{n-1} A[i*n+j] * y_1[j]
	#   x2[i] += sum_{j=0}^{n-1} A[j*n+i] * y_2[j]  (since (A^T)[i,j] = A[j,i])

	# We'll use scalar SSE2 for clarity, or we could use SIMD. Let me think about SIMD.
	# Actually, let's do this with inner product computations.
	# For each row i of A, compute dot product with y_1 and add to x1[i].
	# For each column i of A (which is row i of A^T), compute dot product with y_2 and add to x2[i].

	# Let me write a straightforward implementation.

	# Save registers
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15
	movq    %rsp, %rbp

	# Load arguments
	movq    %rdi, %r12      # n
	movq    %rsi, %r13      # x1
	movq    %rdx, %r14      # x2
	movq    %rcx, %r15      # y_1
	movq    %r8,  %rbx      # y_2
	movq    %r9,  %rax      # A

	# Compute x1 = x1 + A * y_1
	# For each row i: x1[i] += dot(A[i], y_1)
	
	# Outer loop over rows i = 0 to n-1
	movq    $0, %rcx         # i = 0
.Lrow_loop_x1:
	cmpq    %r12, %rcx
	jge     .Ldone_x1

	# For row i, compute dot product of A[i*n .. i*n+n-1] with y_1
	movq    %rcx, %rdi      # i for multiplication
	imulq   %r12, %rdi      # rdi = i * n (offset in elements)
	lea     (%rax, %rdi, 8), %rsi   # pointer to A[i*n]

	# Compute dot product of A[i] with y_1
	movsd   (%r13, %rcx, 8), %xmm0  # x1[i]
	pxor    %xmm1, %xmm1            # accumulator for dot product
	movq    $0, %r8              # j = 0
.Ldot_x1_inner:
	cmpq    %r12, %r8
	jge     .Ldot_x1_done
	movsd   (%rsi, %r8, 8), %xmm2   # A[i*n + j]
	mulsd   (%r15, %r8, 8), %xmm2   # A[i*n+j] * y_1[j]
	addsd   %xmm2, %xmm1             # accumulate
	addq    $1, %r8
	jmp     .Ldot_x1_inner
.Ldot_x1_done:
	addsd   %xmm1, %xmm0
	movsd   %xmm0, (%r13, %rcx, 8)

	addq    $1, %rcx
	jmp     .Lrow_loop_x1
.Ldone_x1:

	# Compute x2 = x2 + A^T * y_2
	# (A^T)[i,j] = A[j,i], so x2[i] += sum_{j=0}^{n-1} A[j*n+i] * y_2[j]
	
	movq    $0, %rcx         # i = 0
.Lrow_loop_x2:
	cmpq    %r12, %rcx
	jge     .Ldone_x2

	# For column i of A, compute dot product with y_2
	# A[j*n + i] for j = 0 to n-1
	movq    $0, %r8              # j = 0
	pxor    %xmm1, %xmm1            # accumulator
	movsd   (%r14, %rcx, 8), %xmm0  # x2[i]
.Ldot_x2_inner:
	cmpq    %r12, %r8
	jge     .Ldot_x2_done
	# Compute A[j*n + i]
	movq    %r8, %rdi
	imulq   %r12, %rdi
	addq    %rcx, %rdi
	movsd   (%rax, %rdi, 8), %xmm2   # A[j*n + i]
	mulsd   (%rbx, %r8, 8), %xmm2    # * y_2[j]
	addsd   %xmm2, %xmm1
	addq    $1, %r8
	jmp     .Ldot_x2_inner
.Ldot_x2_done:
	addsd   %xmm1, %xmm0
	movsd   %xmm0, (%r14, %rcx, 8)

	addq    $1, %rcx
	jmp     .Lrow_loop_x2
.Ldone_x2:

	# Restore registers and return
	movq    %rbp, %rsp
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size mvt, .-mvt
