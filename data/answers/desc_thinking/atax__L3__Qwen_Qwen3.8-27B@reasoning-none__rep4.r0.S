	.text
	.globl atax
	.type atax, @function

# void atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
# System V ABI:
#   %rdi = m
#   %rsi = n
#   %rdx = A
#   %rcx = x
#   %r8  = y
#   %r9  = tmp
#
# We need to compute: y = A^T * (A * x)
# Step 1: tmp = A * x, where tmp[i] = sum_j A[i][j] * x[j] for i=0..m-1
# Step 2: y = A^T * tmp, where y[j] = sum_i A[i][j] * tmp[i] for j=0..n-1

atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    pushq   %r9
    pushq   %r8
    pushq   %rcx
    pushq   %rdx
    pushq   %rsi
    pushq   %rdi

    # Load arguments
    popq    %r15          # m
    popq    %r14          # n
    popq    %r13          # A
    popq    %r12          # x
    popq    %r11          # y
    popq    %r10          # tmp
    popq    %r9           # unused, was original r9
    popq    %r8           # unused
    popq    %rcx          # unused
    popq    %rdx          # unused
    popq    %rsi          # unused
    popq    %rdi          # unused

    # %r15 = m
    # %r14 = n
    # %r13 = A
    # %r12 = x
    # %r11 = y
    # %r10 = tmp

    # Step 1: tmp[i] = sum_j A[i][j] * x[j], for i in 0..m-1
    # We'll process 4 doubles at a time using SSE2/AVX.
    # For each row i, we load 4 elements of x, multiply by 4 elements of A row, sum.

    # Let's use a simple loop: for each row i (0..m-1):
    #   tmp[i] = dot product of A[i*n .. i*n+n-1] and x[0..n-1]

    # We'll use scalar or vectorized dot product.
    # For simplicity and correctness, let's do a straightforward approach.

    # Outer loop over i = 0 to m-1
    # Inner loop over j = 0 to n-1

    # Let's use register aliases for clarity:
    # We'll use %rax for loop counter, %rbx for base pointer

    # Step 1: Compute tmp = A * x
    xorl    %eax, %eax    # i = 0
    cmpq    $0, %r15
    jle     .Ldone_step1

.Lrow_loop:
    # i = %rax
    # base of row i in A: %r13 + i*n*8
    movq    %r15, %rdx
    imulq   %rax, %rdx    # rdx = i * n
    leaq    (%r13, %rdx, 8), %rbx  # rbx = &A[i][0]

    # Compute dot product: sum = 0
    # We'll process j from 0 to n-1
    xorl    %ecx, %ecx    # j = 0
    cmpq    $0, %r14
    jle     .Lstore_tmp

.Lcol_loop:
    # Load A[i][j] and x[j]
    movsd   8*(%rbx, %rcx, 8), %xmm0
    movsd   8*(%r12, %rcx, 8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm2
    incq    %rcx
    cmpq    %r14, %rcx
    jl      .Lcol_loop

.Lstore_tmp:
    movsd   %xmm2, 8*(%r10, %rax, 8)  # tmp[i] = result
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lrow_loop

.Ldone_step1:

    # Step 2: y[j] = sum_i A[i][j] * tmp[i], for j in 0..n-1
    # For each column j, we need to accumulate over all rows i.
    # y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]

    xorl    %eax, %eax    # j = 0
    cmpq    $0, %r14
    jle     .Ldone

.Lcol_outer:
    # j = %rax
    # We'll accumulate y[j] = 0
    xorps   %xmm0, %xmm0  # accumulator for y[j]

    # Loop over i = 0 to m-1
    xorl    %ecx, %ecx    # i = 0
    cmpq    $0, %r15
    jle     .Lstore_y

.Lrow_inner:
    # i = %ecx
    # A[i][j] is at A[i*n + j], offset = i*n*8 + j*8
    movq    %r14, %rdx
    imulq   %rcx, %rdx    # rdx = i * n
    # offset in A: (i*n + j) * 8
    movq    %r14, %rdx
    imulq   %rcx, %rdx    # rdx = i*n
    addq    %rax, %rdx    # rdx = i*n + j
    leaq    8*(%r13, %rdx, 8), %rbx  # rbx = &A[i][j]
    # Actually, leaq with 8* multiplier: leaq (offset)*8(%r13), %rbx
    # Let me redo:
    movq    %r14, %rdx
    imulq   %rcx, %rdx    # rdx = i * n
    addq    %rax, %rdx    # rdx = i*n + j
    leaq    8*(%rdx), %rsi  # rsi = (i*n+j)*8
    leaq    (%r13, %rsi, 1), %rbx  # rbx = &A[i*n+j]

    movsd   (%rbx), %xmm1
    movsd   8*(%r10, %rcx, 8), %xmm2  # tmp[i]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .Lrow_inner

.Lstore_y:
    movsd   %xmm0, 8*(%r11, %rax, 8)  # y[j] = result
    incq    %rax
    cmpq    %r14, %rax
    jl      .Lcol_outer

.Ldone:
    popq    %rdi
    popq    %rsi
    popq    %rdx
    popq    %rcx
    popq    %r8
    popq    %r9
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

	.size atax, .-atax
