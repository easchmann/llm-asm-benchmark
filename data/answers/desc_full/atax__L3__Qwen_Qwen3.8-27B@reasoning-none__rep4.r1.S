    .text
    .globl atax
    .p2align 4

# atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# Computes: y = A^T * (A * x)
#   Step 1: tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]   for i in [0, m)
#   Step 2: y[j]   = sum_{i=0}^{m-1} A[i*n + j] * tmp[i] for j in [0, n)
#
# System V x86-64: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp

    .type atax, @function
atax:
    pushq   %rbp
    pushq   %r15
    pushq   %r14
    pushq   %r13
    pushq   %r12
    pushq   %rbx

    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A base
    movq    %rcx, %r15          # r15 = x base
    movq    %r8,  %rbx          # rbx = y base
    movq    %r9,  %r11          # r11 = tmp base

    movq    %rsp, %rbp

    # ========== Step 1: tmp = A * x ==========
    # tmp[i] = dot(A[i*n..], x, n)
    
    testq   %r12, %r12
    jle     .Lstep2
    
    movq    $0, %r10            # r10 = i (outer loop counter)
.Louter1:
    # Compute pointer to A[i*n]
    movq    %r10, %rax
    imulq   %r13, %rax          # rax = i * n
    imulq   $8, %rax            # rax = i * n * 8
    addq    %r14, %rax          # rax = &A[i*n]
    
    # Inner loop: dot product of rax[0..n-1] with r15[0..n-1]
    movq    %r13, %rcx          # rcx = j = 0
    pxor    %xmm0, %xmm0        # accumulator
    
    testq   %rcx, %rcx
    jz      .Lstore1
    
.Linner1:
    movsd   (%rax, %rcx, 8), %xmm1   # xmm1 = A[i*n + j]
    movsd   (%r15, %rcx, 8), %xmm2   # xmm2 = x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Linner1
    
.Lstore1:
    movsd   %xmm0, (%r11, %r10, 8)  # tmp[i] = xmm0
    
    incq    %r10
    cmpq    %r12, %r10
    jl      .Louter1

.Lstep2:
    # ========== Step 2: y = A^T * tmp ==========
    # y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
    
    testq   %r13, %r13
    jle     .Ldone
    
    movq    $0, %r10            # r10 = j (outer loop counter)
.Louter2:
    # For column j: A[i*n + j] for i in 0..m-1
    # We need to compute: sum over i of A[i*n + j] * tmp[i]
    # A[i*n + j] = A_base + (i*n + j)*8
    
    movq    %r12, %rcx          # rcx = i = 0
    pxor    %xmm0, %xmm0        # accumulator
    
    testq   %rcx, %rcx
    jz      .Lstore2
    
    # Precompute base offset for column j: A_base + j*8
    leaq    (%r14, %r10, 8), %rsi   # rsi = A_base + j*8
    
.Linner2:
    # A[i*n + j] = rsi + i*n*8
    movq    %rcx, %rax
    imulq   %r13, %rax          # rax = i * n
    imulq   $8, %rax            # rax = i * n * 8
    addq    %rsi, %rax          # rax = &A[i*n + j]
    
    movsd   (%rax), %xmm1       # xmm1 = A[i*n+j]
    movsd   (%r11, %rcx, 8), %xmm2  # xmm2 = tmp[i]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    incq    %rcx
    cmpq    %r12, %rcx
    jl      .Linner2
    
.Lstore2:
    movsd   %xmm0, (%rbx, %r10, 8)  # y[j] = xmm0
    
    incq    %r10
    cmpq    %r13, %r10
    jl      .Louter2

.Ldone:
    popq    %rbx
    popq    %r12
    popq    %r13
    popq    %r14
    popq    %r15
    popq    %rbp
    ret

    .size atax, .-atax
