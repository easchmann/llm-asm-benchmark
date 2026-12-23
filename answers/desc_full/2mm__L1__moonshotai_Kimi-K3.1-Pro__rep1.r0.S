    .text
    .globl mm2
    .type mm2, @function
    .p2align 4
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save the sizes in callee-saved registers.
    movq    %rdi, %r12              # ni
    movq    %rsi, %r13              # nj
    movq    %rdx, %r14              # nk
    movq    %rcx, %r15              # nl
    movq    %r8,  %rbx              # tmp

    # B, C, and D are at 16(%rbp), 24(%rbp), and 32(%rbp).
    # alpha and beta are in xmm0 and xmm1.
    vbroadcastsd %xmm0, %ymm14
    vbroadcastsd %xmm1, %ymm15

    #
    # First multiplication:
    # tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
    #
    movq    %r9, %rsi               # current A row
    movq    %rbx, %rdi              # current tmp row
    movq    16(%rbp), %r11          # B base
    leaq    0(,%r13,8), %r9         # B/tmp row stride in bytes
    xorl    %r8d, %r8d              # i = 0

.L_p1_row:
    xorl    %ecx, %ecx              # j = 0

.L_p1_vector_test:
    leaq    4(%rcx), %rax
    cmpq    %r13, %rax
    jg      .L_p1_scalar_test

    # Four consecutive columns of tmp at once.
    leaq    (%r11,%rcx,8), %r10     # &B[0][j]
    vxorpd  %ymm3, %ymm3, %ymm3     # sums
    xorl    %edx, %edx              # k = 0

.L_p1_vector_k:
    vbroadcastsd (%rsi,%rdx,8), %ymm2
    vmovupd (%r10), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    %r9, %r10               # next row of B
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .L_p1_vector_k

    vmulpd  %ymm14, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi,%rcx,8)
    addq    $4, %rcx
    jmp     .L_p1_vector_test

.L_p1_scalar_test:
    cmpq    %r13, %rcx
    jge     .L_p1_row_done

    leaq    (%r11,%rcx,8), %r10     # &B[0][j]
    vxorpd  %xmm3, %xmm3, %xmm3     # sum = 0
    xorl    %edx, %edx              # k = 0

.L_p1_scalar_k:
    vmovsd  (%rsi,%rdx,8), %xmm2
    vmovsd  (%r10), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    addq    %r9, %r10
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .L_p1_scalar_k

    vmulsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi,%rcx,8)
    incq    %rcx
    jmp     .L_p1_scalar_test

.L_p1_row_done:
    incq    %r8
    leaq    0(,%r14,8), %rax
    addq    %rax, %rsi              # next A row
    addq    %r9, %rdi               # next tmp row
    cmpq    %r12, %r8
    jl      .L_p1_row

    #
    # Second multiplication:
    # D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]
    #
    xorl    %r8d, %r8d              # i = 0
    movq    %rbx, %rsi              # current tmp row
    movq    32(%rbp), %rdi          # current D row
    movq    24(%rbp), %r11          # C base
    leaq    0(,%r15,8), %r9         # C/D row stride in bytes

.L_p2_row:
    xorl    %ecx, %ecx              # j = 0

.L_p2_vector_test:
    leaq    4(%rcx), %rax
    cmpq    %r15, %rax
    jg      .L_p2_scalar_test

    leaq    (%r11,%rcx,8), %r10     # &C[0][j]
    vxorpd  %ymm3, %ymm3, %ymm3
    xorl    %edx, %edx              # k = 0

.L_p2_vector_k:
    vbroadcastsd (%rsi,%rdx,8), %ymm2
    vmovupd (%r10), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    %r9, %r10               # next row of C
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L_p2_vector_k

    vmovupd (%rdi,%rcx,8), %ymm4
    vmulpd  %ymm15, %ymm4, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi,%rcx,8)

    addq    $4, %rcx
    jmp     .L_p2_vector_test

.L_p2_scalar_test:
    cmpq    %r15, %rcx
    jge     .L_p2_row_done

    leaq    (%r11,%rcx,8), %r10     # &C[0][j]
    vxorpd  %xmm3, %xmm3, %xmm3
    xorl    %edx, %edx              # k = 0

.L_p2_scalar_k:
    vmovsd  (%rsi,%rdx,8), %xmm2
    vmovsd  (%r10), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    addq    %r9, %r10
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .L_p2_scalar_k

    vmovsd  (%rdi,%rcx,8), %xmm4
    vmulsd  %xmm1, %xmm4, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi,%rcx,8)

    incq    %rcx
    jmp     .L_p2_scalar_test

.L_p2_row_done:
    incq    %r8
    leaq    0(,%r13,8), %rax
    addq    %rax, %rsi              # next tmp row
    addq    %r9, %rdi               # next D row
    cmpq    %r12, %r8
    jl      .L_p2_row

    vzeroupper

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
