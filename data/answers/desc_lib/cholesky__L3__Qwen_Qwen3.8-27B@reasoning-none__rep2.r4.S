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

    xorl    %eax, %eax      # k = 0, return value

.Lk_loop:
    # k = rax
    # Check if k >= n
    cmpq    %r12, %rax
    jge     .Ldone

    # Compute A[k][k] address: offset = k*n + k
    movq    %rax, %rbx
    imulq   %r12, %rbx
    addq    %rax, %rbx
    leaq    (%r13, %rbx, 8), %r14   # r14 = &A[k][k]

    # t = A[k][k]
    movsd   (%r14), %xmm0

    # If k > 0, subtract sum of squares of A[k][0..k-1]
    testq   %rax, %rax
    jz      .Lcheck_t

    # j from 0 to k-1
    # A[k][j] for j from 0 to k-1 are at addresses A + (k*n + j)*8
    # Base = A + k*n*8 = r14 - k*8 (since r14 = A + (k*n + k)*8)
    # r14 = A + (k*n + k)*8 = A + k*n*8 + k*8
    # So A + k*n*8 = r14 - k*8
    movq    %rax, %rcx
    leaq    0(%r14), %r15
    # We need r15 = r14 - k*8
    # Can't use negative scale, so compute separately
    movq    %rax, %rcx
    imulq   $8, %rcx        # rcx = k*8
    subq    %rcx, %r15      # r15 = &A[k][0]
    xorl    %edx, %edx      # j = 0

.Lj_inner:
    movsd   (%r15), %xmm1   # xmm1 = A[k][j]
    mulsd   %xmm1, %xmm1    # xmm1 = A[k][j]^2
    subsd   %xmm1, %xmm0    # xmm0 = t -= A[k][j]^2

    addq    $8, %r15        # next j
    incq    %rdx
    cmpq    %rax, %rdx
    jl      .Lj_inner

.Lcheck_t:
    # Check if t <= 0
    xorpd   %xmm1, %xmm1    # xmm1 = 0.0
    ucomisd %xmm1, %xmm0
    ja      .Lok            # if xmm0 > 0, ok
    # If xmm0 <= 0 or unordered, return k+1
    incq    %rax            # return k+1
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
    movsd   %xmm0, (%r14)

    # Now for i = k+1 to n-1: A[i][k] /= Lkk
    leaq    1(%rax), %r15   # r15 = i = k+1
    cmpq    %r12, %r15
    jge     .Lnext_k

    # Compute starting address: A[(k+1)*n + k]
    movq    %r15, %rbx
    imulq   %r12, %rbx
    addq    %rax, %rbx
    leaq    (%r13, %rbx, 8), %r14   # r14 = &A[k+1][k]

    # Step size is n*8
    movq    %r12, %rbx
    shlq    $3, %rbx      # rbx = n*8

.Li_inner:
    movsd   (%r14), %xmm1   # xmm1 = A[i][k]
    divsd   %xmm0, %xmm1    # xmm1 = A[i][k] / Lkk
    movsd   %xmm1, (%r14)

    addq    %rbx, %r14
    incq    %r15
    cmpq    %r12, %r15
    jl      .Li_inner

.Lnext_k:
    incq    %rax
    jmp     .Lk_loop

.Ldone:
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret

    .size cholesky, .-cholesky
