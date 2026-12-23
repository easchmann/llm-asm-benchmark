    .text
    .globl gesummv
    .type gesummv, @function

gesummv:
    # void gesummv(long n, double alpha, double beta, const double *A, const double *B, double *tmp, const double *x, double *y)
    # System V AMD64 calling convention:
    # rdi = n
    # rsi = pointer to alpha (double)
    # rdx = pointer to beta (double)
    # rcx = A (pointer)
    # r8  = B (pointer)
    # r9  = tmp (pointer)
    # [rsp+8]  = x (pointer)
    # [rsp+16] = y (pointer)

    push   %rbp
    push   %rbx
    push   %r12
    push   %r13
    push   %r14
    push   %r15

    mov    %rdi, %r12      # n
    movsd  (%rsi), %xmm0   # alpha
    movsd  (%rdx), %xmm1   # beta
    mov    %rcx, %r13      # A pointer
    mov    %r8,  %r14      # B pointer
    mov    %r9,  %r15      # tmp pointer
    mov    48(%rsp), %rbx  # x pointer
    mov    56(%rsp), %r11  # y pointer

    test   %r12, %r12
    jle    .done

    xor    %rcx, %rcx      # row index i = 0

.row_loop:
    mov    %r12, %rax
    imul   %rcx, %rax      # rax = i * n
    
    lea    (%r13, %rax, 8), %r10  # &A[i][0]
    lea    (%r14, %rax, 8), %r8   # &B[i][0]
    
    pxor   %xmm2, %xmm2
    xor    %rax, %rax

.inner_A:
    cmp    %r12, %rax
    je     .after_A
    lea    (%r10, %rax, 8), %rdx
    movsd  (%rdx), %xmm3
    lea    (%rbx, %rax, 8), %rdx
    movsd  (%rdx), %xmm4
    mulsd  %xmm4, %xmm3
    addsd  %xmm3, %xmm2
    inc    %rax
    jmp    .inner_A

.after_A:
    lea    (%r15, %rcx, 8), %rdx
    movsd  %xmm2, (%rdx)

    pxor   %xmm3, %xmm3
    xor    %rax, %rax

.inner_B:
    cmp    %r12, %rax
    je     .after_B
    lea    (%r8, %rax, 8), %rdx
    movsd  (%rdx), %xmm4
    lea    (%rbx, %rax, 8), %rdx
    movsd  (%rdx), %xmm5
    mulsd  %xmm5, %xmm4
    addsd  %xmm4, %xmm3
    inc    %rax
    jmp    .inner_B

.after_B:
    movsd  %xmm2, %xmm4
    mulsd  %xmm0, %xmm4
    movsd  %xmm3, %xmm5
    mulsd  %xmm1, %xmm5
    addsd  %xmm5, %xmm4

    lea    (%r11, %rcx, 8), %rdx
    movsd  %xmm4, (%rdx)

    inc    %rcx
    cmp    %r12, %rcx
    jl     .row_loop

.done:
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbx
    pop    %rbp
    ret

    .size gesummv, .-gesummv
