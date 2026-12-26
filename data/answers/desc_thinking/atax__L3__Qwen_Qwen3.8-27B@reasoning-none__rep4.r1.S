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
# Step 1: tmp[i] = sum_j A[i][j] * x[j] for i=0..m-1
# Step 2: y[j] = sum_i A[i][j] * tmp[i] for j=0..n-1

atax:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments
    movq    %rdi, %r15          # r15 = m
    movq    %rsi, %r14          # r14 = n
    movq    %rdx, %r13          # r13 = A
    movq    %rcx, %r12          # r12 = x
    movq    %r8,  %rbx          # rbx = y
    movq    %r9,  %r11          # r11 = tmp

    # Step 1: Compute tmp = A * x
    # tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]
    xorl    %eax, %eax          # i = 0
    cmpq    $0, %r15
    jle     .Ldone_step1

.Lrow_loop:
    # i = %rax
    # Compute dot product of row i of A with x
    # A row i starts at A + i*n
    movq    %r14, %rdx
    imulq   %rax, %rdx          # rdx = i * n
    leaq    (%r13, %rdx, 8), %r10  # r10 = &A[i*n] = &A[i][0]

    # Dot product accumulator
    xorps   %xmm0, %xmm0        # accumulator = 0.0

    xorl    %ecx, %ecx          # j = 0
    cmpq    $0, %r14
    jle     .Lstore_tmp

.Lcol_loop:
    # Load A[i][j] and x[j]
    movsd   8*(%r10, %rcx, 8), %xmm1   # A[i][j]
    movsd   8*(%r12, %rcx, 8), %xmm2   # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r14, %rcx
    jl      .Lcol_loop

.Lstore_tmp:
    movsd   %xmm0, 8*(%r11, %rax, 8)   # tmp[i] = accumulator
    incq    %rax
    cmpq    %r15, %rax
    jl      .Lrow_loop

.Ldone_step1:

    # Step 2: Compute y = A^T * tmp
    # y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
    xorl    %eax, %eax          # j = 0
    cmpq    $0, %r14
    jle     .Ldone

.Lcol_outer:
    # j = %rax
    # Accumulator for y[j]
    xorps   %xmm0, %xmm0        # accumulator = 0.0

    xorl    %ecx, %ecx          # i = 0
    cmpq    $0, %r15
    jle     .Lstore_y

.Lrow_inner:
    # i = %ecx, j = %rax
    # A[i][j] is at A + (i*n + j)
    movq    %r14, %rdx
    imulq   %rcx, %rdx          # rdx = i * n
    addq    %rax, %rdx          # rdx = i*n + j
    leaq    8*(%r13, %rdx, 8), %r10  # r10 = &A[i*n + j]

    movsd   (%r10), %xmm1                    # A[i][j]
    movsd   8*(%r11, %rcx, 8), %xmm2        # tmp[i]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .Lrow_inner

.Lstore_y:
    movsd   %xmm0, 8*(%rbx, %rax, 8)   # y[j] = accumulator
    incq    %rax
    cmpq    %r14, %rax
    jl      .Lcol_outer

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

	.size atax, .-atax
