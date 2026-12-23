    .text
    .globl mvt
    .p2align 4
mvt:
    # Arguments (System V AMD64 ABI):
    #   %rdi = n
    #   %rsi = x1
    #   %rdx = x2
    #   %rcx = y_1
    #   %r8  = y_2
    #   %r9  = A

    # Save callee-saved registers we will use
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rdi, %rbp        # rbp = n
    movq    %rsi, %r12        # r12 = x1
    movq    %rdx, %r13        # r13 = x2
    movq    %rcx, %r14        # r14 = y_1
    movq    %r8,  %r15        # r15 = y_2
    # A is in %r9, keep it

    # n is in %rbp (as 64-bit)
    # We'll loop with a counter

    movq    $0, %rax          # i = 0

.Louter1:
    # for (long i = 0; i < n; i++)
    #   for (long j = 0; j < n; j++)
    #       x1[i] = x1[i] + A[i*n + j] * y_1[j];
    cmpq    %rax, %rbp
    je      .Louter1_done
    # i = %rax
    movq    $0, %rcx          # j = 0
.Linner1:
    cmpq    %rbp, %rcx
    je      .Linner1_done
    # j = %rcx
    # index_A = i * n + j
    movq    %rbp, %rdx
    imulq   %rax, %rdx        # rdx = i * n
    addq    %rcx, %rdx        # rdx = i*n + j
    # A[rdx] is a double at (A + rdx*8)
    leaq    (%r9, %rdx, 8), %rdx
    movsd   (%rdx), %xmm0     # xmm0 = A[i*n+j]
    # y_1[j]
    movsd   (%r14, %rcx, 8), %xmm1  # xmm1 = y_1[j]
    mulsd   %xmm1, %xmm0       # xmm0 = A[i*n+j] * y_1[j]
    # x1[i]
    leaq    (%r12, %rax, 8), %rdx
    movsd   (%rdx), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdx)      # x1[i] += xmm0
    incq    %rcx
    jmp     .Linner1
.Linner1_done:
    incq    %rax
    jmp     .Louter1
.Louter1_done:

    # Second part:
    # for (long i = 0; i < n; i++)
    #   for (long j = 0; j < n; j++)
    #       x2[i] = x2[i] + A[j*n + i] * y_2[j];

    movq    $0, %rax          # i = 0
.Louter2:
    cmpq    %rax, %rbp
    je      .Louter2_done
    # i = %rax
    movq    $0, %rcx          # j = 0
.Linner2:
    cmpq    %rbp, %rcx
    je      .Linner2_done
    # j = %rcx
    # index_A = j * n + i
    movq    %rbp, %rdx
    imulq   %rcx, %rdx        # rdx = j * n
    addq    %rax, %rdx        # rdx = j*n + i
    # A[rdx]
    leaq    (%r9, %rdx, 8), %rdx
    movsd   (%rdx), %xmm0     # xmm0 = A[j*n+i]
    # y_2[j]
    movsd   (%r15, %rcx, 8), %xmm1  # xmm1 = y_2[j]
    mulsd   %xmm1, %xmm0       # xmm0 = A[j*n+i] * y_2[j]
    # x2[i]
    leaq    (%r13, %rax, 8), %rdx
    movsd   (%rdx), %xmm2
    addsd   %xmm0, %xmm2
    movsd   %xmm2, (%rdx)      # x2[i] += xmm0
    incq    %rcx
    jmp     .Linner2
.Linner2_done:
    incq    %rax
    jmp     .Louter2
.Louter2_done:

    # Restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    ret
    .size mvt, .-mvt
