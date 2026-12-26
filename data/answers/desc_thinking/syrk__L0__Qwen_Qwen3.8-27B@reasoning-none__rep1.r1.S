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

    movq  %rdi, %r14        # r14 = n
    movq  %rsi, %r15        # r15 = m
    movq  %rdx, %r11        # r11 = C
    movq  %r8,  %r12        # r12 = A

    # Save alpha and beta on stack (callee-saved area, we use red zone? 
    # Actually, we should save to stack since we might overwrite xmm registers)
    # Let's use the stack for alpha and beta
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $16, %rsp
    movsd   %xmm0, -8(%rbp)    # alpha
    movsd   %xmm1, -16(%rbp)   # beta

    # i = 0
    xorq    %rax, %rax

.syrk_i_loop:
    cmpq    %r14, %rax
    jge     .syrk_done

    # Compute row pointer for C: C + i * n * 8
    movq    %rax, %rcx
    imulq   %r14, %rcx
    leaq    (%r11, %rcx, 8), %r13   # r13 = &C[i][0]

    # Compute row pointer for A: A + i * m * 8
    movq    %rax, %rcx
    imulq   %r15, %rcx
    leaq    (%r12, %rcx, 8), %r10   # r10 = &A[i][0]

    # Phase 1: Multiply C[i][0..i] by beta
    xorq    %rdx, %rdx              # j = 0

.syrk_beta_loop:
    cmpq    %rax, %rdx
    ja      .syrk_phase2
    leaq    (%r13, %rdx, 8), %rcx
    movsd   (%rcx), %xmm2
    mulsd   -16(%rbp), %xmm2
    movsd   %xmm2, (%rcx)
    incq    %rdx
    jmp     .syrk_beta_loop

.syrk_phase2:
    # k loop
    xorq    %rdx, %rdx              # k = 0

.syrk_k_loop:
    cmpq    %r15, %rdx
    jge     .syrk_next_i

    # a_ik = A[i][k]
    leaq    (%r10, %rdx, 8), %rcx
    movsd   (%rcx), %xmm3

    # j loop
    xorq    %rsi, %rsi              # j = 0

.syrk_j_loop:
    cmpq    %rax, %rsi
    ja      .syrk_next_k

    # a_jk = A[j][k]
    movq    %rsi, %rcx
    imulq   %r15, %rcx
    leaq    (%r12, %rcx, 8), %rcx
    addq    %rdx, %rcx
    movsd   (%rcx), %xmm4

    # temp = alpha * a_ik * a_jk
    mulsd   %xmm4, %xmm3
    mulsd   -8(%rbp), %xmm3

    # C[i][j] += temp
    leaq    (%r13, %rsi, 8), %rcx
    addsd   (%rcx), %xmm3
    movsd   %xmm3, (%rcx)

    incq    %rsi
    jmp     .syrk_j_loop

.syrk_next_k:
    incq    %rdx
    jmp     .syrk_k_loop

.syrk_next_i:
    incq    %rax
    jmp     .syrk_i_loop

.syrk_done:
    addq    $16, %rsp
    popq    %rbp
    ret

    .size syrk, .-syrk
