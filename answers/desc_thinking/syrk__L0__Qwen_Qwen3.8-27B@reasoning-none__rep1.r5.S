    .text
    .globl syrk
    .type syrk, @function

syrk:
    # System V calling convention:
    # %rdi = n
    # %rsi = m  
    # %rdx = C
    # %r8  = A
    # %xmm0 = alpha
    # %xmm1 = beta

    # Prologue
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $64, %rsp

    # Save callee-saved registers
    movq    %r12, -8(%rbp)
    movq    %r13, -16(%rbp)
    movq    %r14, -24(%rbp)
    movq    %r15, -32(%rbp)

    # Store alpha and beta on stack
    movsd   %xmm0, -40(%rbp)
    movsd   %xmm1, -48(%rbp)

    # Save arguments
    movq    %rdi, %r14          # r14 = n
    movq    %rsi, %r15          # r15 = m
    movq    %rdx, %r12          # r12 = C
    movq    %r8,  %r13          # r13 = A

    xorq    %rax, %rax          # i = 0

.syrk_i_loop:
    cmpq    %r14, %rax
    jge     .syrk_done

    # Compute row pointers
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    (%r12, %rcx, 8), %rdi   # rdi = &C[i][0]

    movq    %rax, %rcx
    imulq   %r15, %rcx
    leaq    (%r13, %rcx, 8), %rsi   # rsi = &A[i][0]

    # Phase 1: scale C[i][0..i] by beta
    xorq    %rdx, %rdx            # j = 0

.syrk_beta_loop:
    cmpq    %rax, %rdx
    ja      .syrk_phase2
    movsd   (%rdi, %rdx, 8), %xmm2
    mulsd   -48(%rbp), %xmm2
    movsd   %xmm2, (%rdi, %rdx, 8)
    incq    %rdx
    jmp     .syrk_beta_loop

.syrk_phase2:
    # k loop
    xorq    %rdx, %rdx            # k = 0

.syrk_k_loop:
    cmpq    %r15, %rdx
    jge     .syrk_next_i

    movsd   (%rsi, %rdx, 8), %xmm3   # a_ik = A[i][k]

    xorq    %rcx, %rcx            # j = 0

.syrk_j_loop:
    cmpq    %rax, %rcx
    ja      .syrk_next_k

    # Compute address of A[j][k] = A + j*m + k
    movq    %rcx, %r11
    imulq   %r15, %r11
    addq    %rdx, %r11
    leaq    (%r13, %r11, 8), %r10

    movsd   (%r10), %xmm4         # a_jk

    # C[i][j] += alpha * a_ik * a_jk
    mulsd   %xmm4, %xmm3
    mulsd   -40(%rbp), %xmm3
    addsd   (%rdi, %rcx, 8), %xmm3
    movsd   %xmm3, (%rdi, %rcx, 8)

    incq    %rcx
    jmp     .syrk_j_loop

.syrk_next_k:
    incq    %rdx
    jmp     .syrk_k_loop

.syrk_next_i:
    incq    %rax
    jmp     .syrk_i_loop

.syrk_done:
    movq    -8(%rbp), %r12
    movq    -16(%rbp), %r13
    movq    -24(%rbp), %r14
    movq    -32(%rbp), %r15

    addq    $64, %rsp
    popq    %rbp
    ret

    .size syrk, .-syrk
