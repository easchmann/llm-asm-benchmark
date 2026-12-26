	.text
	.globl atax
	.type atax, @function
	.p2align 4

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V AMD64 calling convention:
#   rdi = m
#   rsi = n
#   rdx = A   (m x n, row-major)
#   rcx = x   (n doubles)
#   r8  = y   (n doubles, output)
#   r9  = tmp (m doubles, scratch)
#
# We compute y = A^T * (A * x)
# Step 1: tmp = A * x  (length m)
#   tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
# Step 2: y = A^T * tmp (length n)
#   y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]

# Save callee-saved registers we use: r12, r13, r14, r15
# Also rbx, rbp (if we use them)

	# We'll use:
	# r12 = m
	# r13 = n
	# r14 = A
	# r15 = x
	# rbx = y
	# rbp = tmp

	# xmm0, xmm1, xmm2, xmm3 for accumulators
	# We'll use SSE2 for double-precision

atax:
	pushq   %rbp
	pushq   %rbx
	pushq   %r12
	pushq   %r13
	pushq   %r14
	pushq   %r15

	# rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
	movq    %rdi, %r12      # r12 = m
	movq    %rsi, %r13      # r13 = n
	movq    %rdx, %r14      # r14 = A
	movq    %rcx, %r15      # r15 = x
	movq    %r8, %rbx       # rbx = y
	movq    %r9, %rbp       # rbp = tmp

	# If n == 0, nothing to do (but n >= 1 per spec)
	# If m == 0, nothing to do (but m >= 1 per spec)

	# ------------------------------------------------------------------
	# Step 1: tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j], for i=0..m-1
	# ------------------------------------------------------------------

	# We'll loop over rows of A. For each row i, compute dot product
	# of A[i*n .. i*n+n-1] with x[0..n-1].

	# Use a loop over i (0 to m-1).
	# For each i:
	#   acc = 0
	#   for j = 0 to n-1:
	#     acc += A[i*n+j] * x[j]
	#   tmp[i] = acc

	# We can vectorize the inner loop. Let's do a simple scalar approach
	# first for correctness, then consider vectorization.

	# Actually, let's do a reasonable vectorized approach using SSE2.
	# Process 4 doubles at a time in the inner loop.

	movq    $0, %r12        # row index i = 0 (reuse r12 temporarily? No, r12 is m)
	# Let me use different registers.

	# Let me restructure:
	# r12 = m, r13 = n, r14 = A, r15 = x, rbx = y, rbp = tmp
	# Use rcx, rdx, rsi, rdi for loop variables? But they're clobbered? No,
	# we've saved what we need. Actually rcx, rdx, rsi, rdi are caller-saved,
	# but we've already read them into r12-r15, rbx, rbp. So we can use them.

	# Let me use:
	# rcx = current row i
	# rdx = base pointer to current row in A

	movq    $0, %rcx        # i = 0

L_row_start:
	cmpq    %r12, %rcx      # if i >= m, done
	jge     L_step1_done

	# rdx = pointer to A[i*n]
	# rdx = r14 + rcx * r13
	leaq    (%r14, %rcx, 8), %rax   # this is wrong because stride is n*8
	# Actually: A + i*n*8
	movq    %rcx, %rax
	imulq   %r13, %rax
	shlq    $3, %rax       # multiply by 8 (each double is 8 bytes)
	leaq    (%r14, %rax), %rax      # rax = &A[i*n]

	# Now compute dot product of rax (length n) with r15 (x, length n)
	# We'll accumulate in xmm0 (low) and xmm1 (high)? 
	# Let's just use a scalar approach for the inner loop for simplicity,
	# or do a simple vectorized dot product.

	# For now, let's do a scalar inner loop for clarity:
	# j = 0 to n-1
	#   acc += A[i*n+j] * x[j]

	# Actually, let's do a simple vectorized dot product:
	# Process 4 elements at a time with SSE2.

	# Initialize accumulator
	pxor    %xmm0, %xmm0

	# Pointer to start of current row
	movq    %rax, %rdx      # rdx = &A[i*n]
	movq    %r13, %rsi      # rsi = n (remaining)

L_inner_vec:
	cmpq    $4, %rsi
	jl      L_inner_tail

	# Load 4 doubles from A row
	movlpd  (%rdx), %xmm1
	movlpd  16(%rdx), %xmm2

	# Load 4 doubles from x
	movlpd  (%r15), %xmm3
	movlpd  16(%r15), %xmm4

	# Multiply
	mulpd   %xmm3, %xmm1
	mulpd   %xmm4, %xmm2

	# Add to accumulator
	addpd   %xmm1, %xmm0
	addpd   %xmm2, %xmm0

	# Advance pointers
	addq    $32, %rdx
	addq    $32, %r15
	subq    $4, %rsi
	jmp     L_inner_vec

L_inner_tail:
	# Process remaining 1-3 elements scalarly
	cmpq    $0, %rsi
	je      L_inner_done

	# For remaining, do scalar
L_tail_scalar:
	cmpq    $0, %rsi
	je      L_inner_done

	movapd  (%rdx), %xmm1
	movapd  (%r15), %xmm2
	mulpd   %xmm2, %xmm1
	addpd   %xmm1, %xmm0

	addq    $8, %rdx
	addq    $8, %r15
	subq    $1, %rsi
	jmp     L_tail_scalar

L_inner_done:
	# Horizontal add: xmm0 has [sum_lo, sum_hi], we want sum_lo + sum_hi
	movhlpd %xmm0, %xmm1   # xmm1 = [sum_hi, sum_hi]
	addpd   %xmm1, %xmm0   # xmm0 = [sum_lo+sum_hi, sum_hi+sum_hi]
	# The low double is the total
	movlpd  %xmm0, (rbp + rcx*8)

	# Store tmp[i]
	# We need to store the low double of xmm0 to tmp[i]
	# Let me redo: store properly

	# Actually let me redo the store:
	# tmp[i] is at rbp + i*8
	movq    %rcx, %rax
	shlq    $3, %rax
	movlpd  %xmm0, (rbp + rax)

	# Next row
	incl    %rcx
	jmp     L_row_start

L_step1_done:
	# ------------------------------------------------------------------
	# Step 2: y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i], for j=0..n-1
	# ------------------------------------------------------------------
	# This is A^T * tmp. For each column j, compute dot product of
	# the j-th column of A with tmp.

	# For j = 0 to n-1:
	#   acc = 0
	#   for i = 0 to m-1:
	#     acc += A[i*n + j] * tmp[i]
	#   y[j] = acc

	movq    $0, %rcx        # j = 0

L_col_start:
	cmpq    %r13, %rcx
	jge     L_step2_done

	# For column j = rcx, compute sum over i
	# A[i*n + j] for i=0..m-1
	# acc = 0
	pxor    %xmm0, %xmm0

	movq    $0, %rdx        # i = 0

L_col_inner:
	cmpq    %r12, %rdx      # if i >= m, done
	jge     L_col_inner_done

	# Load A[i*n + j]
	# A[i*n + j] is at r14 + (i*n + j)*8
	movq    %rdx, %rax
	imulq   %r13, %rax
	addq    %rcx, %rax
	shlq    $3, %rax
	leaq    (%r14, %rax), %rax

	movlpd  (%rax), %xmm1

	# Load tmp[i]
	movq    %rdx, %rax
	shlq    $3, %rax
	movlpd  (rbp + rax), %xmm2

	# Multiply and add
	mulpd   %xmm2, %xmm1
	addpd   %xmm1, %xmm0

	incl    %rdx
	jmp     L_col_inner

L_col_inner_done:
	# Horizontal add
	movhlpd %xmm0, %xmm1
	addpd   %xmm1, %xmm0

	# Store y[j]
	movq    %rcx, %rax
	shlq    $3, %rax
	movlpd  %xmm0, (rbx + rax)

	incl    %rcx
	jmp     L_col_start

L_step2_done:
	# Epilogue
	popq    %r15
	popq    %r14
	popq    %r13
	popq    %r12
	popq    %rbx
	popq    %rbp
	ret

	.size atax, .-atax
	.section .note.GNU-stack,"",@progbits
