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

	# Local variables
	# %rdi = n
	# %rsi = x1
	# %rdx = x2
	# %rcx = y_1
	# %r8  = y_2
	# %r9  = A

	# Use %rbx = i, %r12 = j for loops
	# %r13, %r14, %r15 as temporaries for addresses

	# First loop: for i in 0..n-1, for j in 0..n-1: x1[i] += A[i*n+j] * y_1[j]
	# We can do this efficiently by processing one row at a time.

	# Let's reorganize:
	# For each i:
	#   x1[i] += sum_{j=0}^{n-1} A[i*n+j] * y_1[j]
	# This is essentially a dot product of row i of A with y_1, added to x1[i].

	# For the second part:
	# For each i:
	#   x2[i] += sum_{j=0}^{n-1} A[j*n+i] * y_2[j]
	# This is a dot product of column i of A with y_2, added to x2[i].

	# Let's implement both parts.

	# First part: x1[i] += row_dot(A[i,:], y_1)
	movq    %rdi, %rbx          # rbx = n (loop bound for i)

	# Load x1[i] first, then accumulate
	# We'll use a simple loop structure

	# Actually, let me think about this more carefully.
	# For the first loop, we can do:
	#   for i = 0 to n-1:
	#     x1[i] += dot(A[i*n : i*n+n], y_1)

	# For the second loop:
	#   for i = 0 to n-1:
	#     x2[i] += dot(column i of A, y_2)
	#     column i of A is A[0*n+i], A[1*n+i], ..., A[(n-1)*n+i]

	# Let's start with the first part.

	# First part implementation:
	movq    %rbx, %r13          # r13 = i = 0 (outer loop counter for first part)
	cmpq    %rbx, %r13
	je      .Lfirst_done        # if n == 0 (though n>=1, but just in case)

.Lfirst_outer:
	# i is in %r13
	# Compute base address for row i: A + i * n * 8
	movq    %rbx, %r14
	mulq    %r14, %r14          # This is wrong, let me fix
	# Actually: row_base = A + i * n * 8
	# Let me use different registers

	# %r13 = i
	# %rbx = n
	# row_offset = i * n
	movq    %r13, %r14
	mulq    %rbx, %r14          # r14 = i * n
	leaq    (,%r14,8), %r15     # r15 = i * n * 8
	addq    %r9, %r15           # r15 = A + i * n * 8 (start of row i)

	# y_1 is in %rcx
	# Load x1[i]
	movq    %r13, %r14
	sall    $3, %r14            # r14 = i * 8
	addq    %rsi, %r14          # r14 = x1 + i * 8
	ldr     (%r14), %xmm0       # xmm0 = x1[i]

	# Now accumulate dot product of row i with y_1
	movq    %rbx, %r12          # j = 0 (inner loop counter)
	leaq    (%rcx, %r13, 8), %rax  # This is wrong, y_1 doesn't depend on i for the dot product
	# Actually y_1[j] is independent of i, so we just use %rcx directly

.Lfirst_inner:
	cmpq    %rbx, %r12
	je      .Lfirst_inner_done
	# A[row_start + j]
	leaq    (%r15, %r12, 8), %rax   # rax = address of A[i*n + j]
	ldr     (%rax), %xmm1           # xmm1 = A[i*n + j]
	# y_1[j]
	leaq    (%rcx, %r12, 8), %rax   # rax = address of y_1[j]
	ldr     (%rax), %xmm2           # xmm2 = y_1[j]
	mulpd   %xmm2, %xmm1           # xmm1 = A[i*n+j] * y_1[j]
	addpd   %xmm1, %xmm0           # xmm0 += A[i*n+j] * y_1[j]
	incl    %r12
	jmp     .Lfirst_inner

.Lfirst_inner_done:
	# Store x1[i] = xmm0
	movq    %r13, %r14
	sall    $3, %r14
	addq    %rsi, %r14
	sdr     %xmm0, (%r14)

	incl    %r13
	cmpq    %rbx, %r13
	jl      .Lfirst_outer

.Lfirst_done:

	# Second part: x2[i] += sum_{j=0}^{n-1} A[j*n+i] * y_2[j]
	# This is column i of A dotted with y_2.
	movq    %rbx, %r13          # i = 0
	cmpq    %rbx, %r13
	je      .Lsecond_done

.Lsecond_outer:
	# i is in %r13
	# Load x2[i]
	movq    %r13, %r14
	sall    $3, %r14
	addq    %rdx, %r14          # r14 = x2 + i * 8
	ldr     (%r14), %xmm0       # xmm0 = x2[i]

	# Accumulate: for j = 0 to n-1: x2[i] += A[j*n + i] * y_2[j]
	movq    %rbx, %r12          # j = 0
	# y_2 is in %r8

.Lsecond_inner:
	cmpq    %rbx, %r12
	je      .Lsecond_inner_done
	# A[j*n + i]
	# Compute j*n + i
	movq    %r12, %r14
	mulq    %rbx, %r14          # r14 = j * n
	addq    %r13, %r14          # r14 = j * n + i
	leaq    (,%r14,8), %rax     # rax = (j*n+i) * 8
	addq    %r9, %rax           # rax = A + (j*n+i)*8
	ldr     (%rax), %xmm1       # xmm1 = A[j*n+i]
	# y_2[j]
	leaq    (%r8, %r12, 8), %rax
	ldr     (%rax), %xmm2       # xmm2 = y_2[j]
	mulpd   %xmm2, %xmm1        # xmm1 = A[j*n+i] * y_2[j]
	addpd   %xmm1, %xmm0        # xmm0 += A[j*n+i] * y_2[j]
	incl    %r12
	jmp     .Lsecond_inner

.Lsecond_inner_done:
	# Store x2[i] = xmm0
	movq    %r13, %r14
	sall    $3, %r14
	addq    %rdx, %r14
	sdr     %xmm0, (%r14)

	incl    %r13
	cmpq    %rbx, %r13
	jl      .Lsecond_outer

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
