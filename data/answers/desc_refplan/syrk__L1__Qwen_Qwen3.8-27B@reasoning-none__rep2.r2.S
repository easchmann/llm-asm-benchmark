    .section .text
    .globl syrk
    .type syrk, @function

syrk:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # n in rdi, m in rsi, alpha in xmm0, beta in xmm1, C in rdx, A in rcx
    movaps  %xmm0, %xmm2      # xmm2 = alpha
    movaps  %xmm1, %xmm3      # xmm3 = beta

    # rbx = m & -4
    movq    %rsi, %rbx
    andq    $-4, %rbx

    # r15 = i
    xorq    %r15, %r15

.L_outer:
    cmpq    %rdi, %r15
    jge     .L_done

    # C_row = C + i*n*8
    movq    %r15, %rax
    imulq   %rdi, %rax
    leaq    (%rdx, %rax, 8), %r12

    # A_row_i = A + i*m*8
    movq    %r15, %rax
    imulq   %rsi, %rax
    leaq    (%rcx, %rax, 8), %r13

    # j = 0
    xorq    %r14, %r14

.L_j_loop:
    cmpq    %r15, %r14
    jg      .L_next_i

    # A_row_j = A + j*m*8
    movq    %r14, %rax
    imulq   %rsi, %rax
    leaq    (%rcx, %rax, 8), %r14

    # Dot product: d = sum_{k=0}^{m-1} A_row_i[k] * A_row_j[k]
    # Vector part
    vpxor   %ymm4, %ymm4, %ymm4
    movq    %rbx, %rax

.L_vec_dot:
    testq   %rax, %rax
    jle     .L_scalar_dot
    vmovupd (%r13, %rax, 8), %ymm5
    vmulpd  (%r14, %rax, 8), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    addq    $4, %rax
    jmp     .L_vec_dot

.L_scalar_dot:
    # Reduce ymm4 to scalar
    vextractf128 $1, %ymm4, %xmm5
    vaddpd     %xmm5, %xmm4, %xmm4
    vshufps    $0x1, %xmm4, %xmm4, %xmm4
    vaddpd     %xmm4, %xmm4, %xmm4

    # Scalar tail
    movq    %rbx, %rax
.L_scalar_tail:
    cmpq    %rsi, %rax
    jge     .L_c_update
    vmovsd  (%r13, %rax, 8), %xmm5
    vmulsd  (%r14, %rax, 8), %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    addq    $1, %rax
    jmp     .L_scalar_tail

.L_c_update:
    # C_row[j] = beta * C_row[j] + alpha * d
    # d in xmm4
    leaq    (%r12, %r14, 8), %rax
    vmulsd  (%rax), %xmm3, %xmm5      # xmm5 = beta * C[i][j]
    vmulsd  %xmm2, %xmm4, %xmm4      # xmm4 = alpha * d
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rax)

    addq    $1, %r14
    jmp     .L_j_loop

.L_next_i:
    addq    $1, %r15
    jmp     .L_outer

.L_done:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

    .size syrk, .-syrk
