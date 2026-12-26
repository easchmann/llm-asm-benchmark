    .text
    .globl mm3
    .type mm3, @function

mm3:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Preserve all dimensions and the original E pointer.
    movq    %rdi, %r12              # r12 = ni
    movq    %rsi, %r13              # r13 = nj
    movq    %rdx, %r14              # r14 = nk
    movq    %rcx, %r15              # r15 = nl
    movq    %r8,  %rbx              # rbx = nm
    movq    %r9,  -48(%rbp)         # local slot = E

    #
    # Stage 1: E = A * B
    #
    # r10 = current A row, r9 = sequential E output pointer
    # r11 = B row stride, rax = nj rounded down to a multiple of 4
    #
    movq    16(%rbp), %r10          # A
    movq    -48(%rbp), %r9          # E
    movq    %r13, %r11
    shlq    $3, %r11                # 8 * nj
    movq    %r13, %rax
    andq    $-4, %rax
    xorl    %edi, %edi              # i = 0

.Lmm3_e_row:
    xorl    %esi, %esi              # j = 0

.Lmm3_e_vector_test:
    cmpq    %rax, %rsi
    jae     .Lmm3_e_scalar_test

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r10, %rcx              # cursor in A(i,0)
    movq    24(%rbp), %r8           # B
    leaq    (%r8,%rsi,8), %r8       # &B(0,j)
    xorl    %edx, %edx              # k = 0

.Lmm3_e_vector_k:
    vbroadcastsd (%rcx), %ymm1
    addq    $8, %rcx
    vmovupd (%r8), %ymm2
    addq    %r11, %r8
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    incq    %rdx
    cmpq    %r14, %rdx              # k < nk
    jb      .Lmm3_e_vector_k

    vmovupd %ymm0, (%r9)
    addq    $32, %r9
    addq    $4, %rsi
    jmp     .Lmm3_e_vector_test

.Lmm3_e_scalar_test:
    cmpq    %r13, %rsi              # j < nj
    jae     .Lmm3_e_row_done

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r10, %rcx
    movq    24(%rbp), %r8
    leaq    (%r8,%rsi,8), %r8
    xorl    %edx, %edx

.Lmm3_e_scalar_k:
    vmovsd  (%rcx), %xmm1
    addq    $8, %rcx
    vmulsd  (%r8), %xmm1, %xmm1
    addq    %r11, %r8
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    cmpq    %r14, %rdx
    jb      .Lmm3_e_scalar_k

    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    incq    %rsi
    jmp     .Lmm3_e_scalar_test

.Lmm3_e_row_done:
    leaq    (%r10,%r14,8), %r10     # advance A row by nk elements
    incq    %rdi
    cmpq    %r12, %rdi              # i < ni
    jb      .Lmm3_e_row

    #
    # Stage 2: F = C * D
    #
    # r10 = current C row, r9 = sequential F output pointer
    # r11 = D row stride, rax = nl rounded down to a multiple of 4
    #
    movq    40(%rbp), %r10          # C
    movq    32(%rbp), %r9           # F
    movq    %r15, %r11
    shlq    $3, %r11                # 8 * nl
    movq    %r15, %rax
    andq    $-4, %rax
    xorl    %edi, %edi              # i = 0

.Lmm3_f_row:
    xorl    %esi, %esi              # j = 0

.Lmm3_f_vector_test:
    cmpq    %rax, %rsi
    jae     .Lmm3_f_scalar_test

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r10, %rcx
    movq    48(%rbp), %r8           # D
    leaq    (%r8,%rsi,8), %r8
    xorl    %edx, %edx

.Lmm3_f_vector_k:
    vbroadcastsd (%rcx), %ymm1
    addq    $8, %rcx
    vmovupd (%r8), %ymm2
    addq    %r11, %r8
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    incq    %rdx
    cmpq    %rbx, %rdx              # k < nm
    jb      .Lmm3_f_vector_k

    vmovupd %ymm0, (%r9)
    addq    $32, %r9
    addq    $4, %rsi
    jmp     .Lmm3_f_vector_test

.Lmm3_f_scalar_test:
    cmpq    %r15, %rsi              # j < nl
    jae     .Lmm3_f_row_done

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r10, %rcx
    movq    48(%rbp), %r8
    leaq    (%r8,%rsi,8), %r8
    xorl    %edx, %edx

.Lmm3_f_scalar_k:
    vmovsd  (%rcx), %xmm1
    addq    $8, %rcx
    vmulsd  (%r8), %xmm1, %xmm1
    addq    %r11, %r8
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    cmpq    %rbx, %rdx
    jb      .Lmm3_f_scalar_k

    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    incq    %rsi
    jmp     .Lmm3_f_scalar_test

.Lmm3_f_row_done:
    leaq    (%r10,%rbx,8), %r10     # advance C row by nm elements
    incq    %rdi
    cmpq    %r13, %rdi              # i < nj
    jb      .Lmm3_f_row

    #
    # Stage 3: G = E * F
    #
    # r10 = current E row, r9 = sequential G output pointer
    # r11 = F row stride, rax = nl rounded down to a multiple of 4
    #
    movq    -48(%rbp), %r10         # E
    movq    56(%rbp), %r9           # G
    movq    %r15, %r11
    shlq    $3, %r11                # 8 * nl
    movq    %r15, %rax
    andq    $-4, %rax
    xorl    %edi, %edi              # i = 0

.Lmm3_g_row:
    xorl    %esi, %esi              # j = 0

.Lmm3_g_vector_test:
    cmpq    %rax, %rsi
    jae     .Lmm3_g_scalar_test

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r10, %rcx
    movq    32(%rbp), %r8           # F
    leaq    (%r8,%rsi,8), %r8
    xorl    %edx, %edx

.Lmm3_g_vector_k:
    vbroadcastsd (%rcx), %ymm1
    addq    $8, %rcx
    vmovupd (%r8), %ymm2
    addq    %r11, %r8
    vmulpd  %ymm2, %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    incq    %rdx
    cmpq    %r13, %rdx              # k < nj
    jb      .Lmm3_g_vector_k

    vmovupd %ymm0, (%r9)
    addq    $32, %r9
    addq    $4, %rsi
    jmp     .Lmm3_g_vector_test

.Lmm3_g_scalar_test:
    cmpq    %r15, %rsi              # j < nl
    jae     .Lmm3_g_row_done

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r10, %rcx
    movq    32(%rbp), %r8
    leaq    (%r8,%rsi,8), %r8
    xorl    %edx, %edx

.Lmm3_g_scalar_k:
    vmovsd  (%rcx), %xmm1
    addq    $8, %rcx
    vmulsd  (%r8), %xmm1, %xmm1
    addq    %r11, %r8
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    cmpq    %r13, %rdx
    jb      .Lmm3_g_scalar_k

    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    incq    %rsi
    jmp     .Lmm3_g_scalar_test

.Lmm3_g_row_done:
    leaq    (%r10,%r13,8), %r10     # advance E row by nj elements
    incq    %rdi
    cmpq    %r12, %rdi              # i < ni
    jb      .Lmm3_g_row

    vzeroupper

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm3, .-mm3
    .section .note.GNU-stack,"",@progbits
