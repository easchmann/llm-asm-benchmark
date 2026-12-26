    .text
    .globl trmm
    .p2align 4
trmm:
    # void trmm(long m, long n, double alpha, const double *A, double *B)
    # %rdi = m, %rsi = n, %xmm0 = alpha, %rdx = A, %rcx = B
    #
    # for i in 0..m-1:
    #   for j in 0..n-1:
    #     for k in i+1..m-1:
    #       B[i*n+j] += A[k*m+i] * B[k*n+j]
    #     B[i*n+j] = alpha * B[i*n+j]

    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %r11
    pushq   %r10
    movq    %rsp, %rbp

    # Save arguments
    movq    %rdi, %r12      # r12 = m
    movq    %rsi, %r13      # r13 = n
    # alpha is in %xmm0, save it
    movsd   %xmm0, %xmm7    # xmm7 = alpha
    movq    %rdx, %r14      # r14 = A
    movq    %rcx, %r15      # r15 = B

    # i = 0
    movq    $0, %r11        # r11 = i

.Louter_i:
    cmpq    %r12, %r11
    je      .Ldone

    # r11 = i
    # Base of row i of B: B + i * n
    movq    %r11, %rax
    mulq    %r13            # rax = i * n
    leaq    (%r15, %rax, 8), %r10   # r10 = &B[i*n]

    # j = 0
    movq    $0, %rbx        # rbx = j
.Linner_j:
    cmpq    %r13, %rbx
    je      .Lnext_i

    # r10 = &B[i*n], rbx = j
    # Load B[i*n + j]
    leaq    (%r10, %rbx, 8), %r9   # r9 = &B[i*n + j]
    movsd   (%r9), %xmm1           # xmm1 = B[i*n + j]

    # k starts at i+1
    leaq    1(%r11), %rcx   # rcx = k
.Linner_k:
    cmpq    %r12, %rcx
    je      .Lscale

    # Compute A[k*m + i]: address = A + (k*m + i) * 8
    movq    %rcx, %rax
    mulq    %r12            # rax = k * m
    addq    %r11, %rax      # rax = k*m + i
    leaq    (%r14, %rax, 8), %r8    # r8 = &A[k*m + i]
    movsd   (%r8), %xmm2           # xmm2 = A[k*m + i]

    # Compute B[k*n + j]: address = B + (k*n + j) * 8
    movq    %rcx, %rax
    mulq    %r13            # rax = k * n
    addq    %rbx, %rax      # rax = k*n + j
    leaq    (%r15, %rax, 8), %r8    # r8 = &B[k*n + j]
    movsd   (%r8), %xmm3           # xmm3 = B[k*n + j]

    # xmm1 += xmm2 * xmm3
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm1

    incq    %rcx
    jmp     .Linner_k

.Lscale:
    # xmm1 = alpha * xmm1
    mulsd   %xmm7, %xmm1

    # Store back to B[i*n + j]
    movsd   %xmm1, (%r9)

    incq    %rbx
    jmp     .Linner_j

.Lnext_i:
    incq    %r11
    jmp     .Louter_i

.Ldone:
    popq    %r10
    popq    %r11
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .section .note.GNU-stack,"",@progbits
