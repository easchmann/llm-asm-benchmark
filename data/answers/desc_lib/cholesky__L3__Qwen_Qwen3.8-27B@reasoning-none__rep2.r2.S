    .text
    .globl cholesky
    .type cholesky, @function

cholesky:
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx

    movq    %rdi, %r12      # r12 = n
    movq    %rsi, %r13      # r13 = A

    xorq    %r14, %r14      # k = 0

.Lk_loop:
    # k = r14
    # Check if k >= n
    cmpq    %r12, %r14
    jge     .Ldone

    # Compute A[k][k] address: offset = k*n + k
    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %r14, %rax
    leaq    (%r13, %rax, 8), %rax

    # t = A[k][k]
    movsd   (%rax), %xmm0

    # If k > 0, subtract sum of squares of A[k][0..k-1]
    testq   %r14, %r14
    jz      .Lcheck_t

    # j from 0 to k-1
    xorq    %r15, %r15      # j = 0
    movq    %r14, %rbx      # rbx = k (upper bound for j)

.Lj_inner:
    # j = r15
    # A[k][j] is at A + (k*n + j)
    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %r15, %rax
    leaq    (%r13, %rax, 8), %rax

    movsd   (%rax), %xmm1   # xmm1 = A[k][j]
    mulsd   %xmm1, %xmm1    # xmm1 = A[k][j]^2
    subsd   %xmm1, %xmm0    # xmm0 = t -= A[k][j]^2

    incq    %r15
    cmpq    %rbx, %r15
    jl      .Lj_inner

.Lcheck_t:
    # Check if t <= 0
    # Use ucomisd to compare xmm0 with 0
    xorpd   %xmm1, %xmm1    # xmm1 = 0.0
    ucomisd %xmm1, %xmm0
    ja      .Lok            # if xmm0 > 0, ok (CF=0, ZF=0, PF=0 => JA)
    # If xmm0 <= 0 or unordered (NaN), return k+1
    leaq    1(%r14), %rax
    movq    %rax, %rdx
    # We need to return in eax/rax
    movq    %rax, %rax
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

.Lok:
    # t > 0, compute Lkk = sqrt(t)
    sqrtsd  %xmm0, %xmm0    # xmm0 = sqrt(t) = L[k][k]

    # Store A[k][k] = Lkk
    movq    %r14, %rax
    imulq   %r12, %rax
    addq    %r14, %rax
    leaq    (%r13, %rax, 8), %rax
    movsd   %xmm0, (%rax)

    # Now for i = k+1 to n-1: A[i][k] /= Lkk
    # If k+1 >= n, skip
    leaq    1(%r14), %r15   # r15 = i = k+1
    cmpq    %r12, %r15
    jge     .Lnext_k

.Li_inner:
    # i = r15
    # A[i][k] is at A + (i*n + k)
    movq    %r15, %rax
    imulq   %r12, %rax
    addq    %r14, %rax
    leaq    (%r13, %rax, 8), %rax

    movsd   (%rax), %xmm1   # xmm1 = A[i][k]
    divsd   %xmm0, %xmm1    # xmm1 = A[i][k] / Lkk
    movsd   %xmm1, (%rax)

    incq    %r15
    cmpq    %r12, %r15
    jl      .Li_inner

.Lnext_k:
    incq    %r14
    jmp     .Lk_loop

.Ldone:
    xorl    %eax, %eax
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size cholesky, .-cholesky
