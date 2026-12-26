    .text
    .globl  gemver
    .type   gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    subq    $128, %rsp

    # Save arguments in local storage.
    movq    %rdi, -8(%rbp)          # n
    movsd   %xmm0, -16(%rbp)        # alpha
    movsd   %xmm1, -24(%rbp)        # beta
    movq    %rsi, -32(%rbp)         # A
    movq    %rdx, -40(%rbp)         # u1
    movq    %rcx, -48(%rbp)         # v1
    movq    %r8,  -56(%rbp)         # u2
    movq    %r9,  -64(%rbp)         # v2
    movq    16(%rbp), %rax
    movq    %rax, -72(%rbp)         # w
    movq    24(%rbp), %rax
    movq    %rax, -80(%rbp)         # x
    movq    32(%rbp), %rax
    movq    %rax, -88(%rbp)         # y
    movq    40(%rbp), %rax
    movq    %rax, -96(%rbp)         # z

    #
    # A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
    #
    movq    -8(%rbp), %r11          # n
    movq    -32(%rbp), %rsi         # current row of A
    xorl    %r8d, %r8d              # i = 0

.L_update_a_i:
    movq    -40(%rbp), %rax
    movsd   (%rax,%r8,8), %xmm2     # u1[i]
    movq    -56(%rbp), %rax
    movsd   (%rax,%r8,8), %xmm3     # u2[i]

    movq    -48(%rbp), %rcx         # v1
    movq    -64(%rbp), %rdx         # v2
    xorl    %r9d, %r9d              # j = 0

.L_update_a_j:
    movsd   (%rsi,%r9,8), %xmm4     # A[i][j]

    movsd   (%rcx,%r9,8), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4

    movsd   (%rdx,%r9,8), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4

    movsd   %xmm4, (%rsi,%r9,8)

    incq    %r9
    cmpq    %r11, %r9
    jb      .L_update_a_j

    leaq    (,%r11,8), %rax
    addq    %rax, %rsi              # advance to the next row
    incq    %r8
    cmpq    %r11, %r8
    jb      .L_update_a_i

    #
    # x[i] += beta * sum_j(A[j][i] * y[j])
    #
    movq    -8(%rbp), %r11
    leaq    (,%r11,8), %r10         # row stride in bytes
    xorl    %r8d, %r8d              # i = 0

.L_update_x_i:
    xorpd   %xmm4, %xmm4            # sum = 0
    movq    -32(%rbp), %rsi
    leaq    (%rsi,%r8,8), %rsi      # &A[0][i]
    movq    -88(%rbp), %rdx         # &y[0]
    xorl    %r9d, %r9d              # j = 0

.L_update_x_j:
    movsd   (%rsi), %xmm5           # A[j][i]
    mulsd   (%rdx), %xmm5           # A[j][i] * y[j]
    addsd   %xmm5, %xmm4

    addq    %r10, %rsi
    addq    $8, %rdx
    incq    %r9
    cmpq    %r11, %r9
    jb      .L_update_x_j

    movq    -80(%rbp), %rcx         # x
    movsd   (%rcx,%r8,8), %xmm5
    movsd   -24(%rbp), %xmm6        # beta
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, (%rcx,%r8,8)

    incq    %r8
    cmpq    %r11, %r8
    jb      .L_update_x_i

    #
    # x[i] += z[i]
    #
    movq    -80(%rbp), %rcx         # x
    movq    -96(%rbp), %rdx         # z
    xorl    %r8d, %r8d

.L_add_z:
    movsd   (%rcx,%r8,8), %xmm4
    addsd   (%rdx,%r8,8), %xmm4
    movsd   %xmm4, (%rcx,%r8,8)

    incq    %r8
    cmpq    %r11, %r8
    jb      .L_add_z

    #
    # w[i] += alpha * sum_j(A[i][j] * x[j])
    #
    movq    -32(%rbp), %rsi         # current row of A
    xorl    %r8d, %r8d              # i = 0

.L_update_w_i:
    xorpd   %xmm4, %xmm4            # sum = 0
    movq    -80(%rbp), %rcx         # x
    xorl    %r9d, %r9d              # j = 0

.L_update_w_j:
    movsd   (%rsi,%r9,8), %xmm5
    mulsd   (%rcx,%r9,8), %xmm5
    addsd   %xmm5, %xmm4

    incq    %r9
    cmpq    %r11, %r9
    jb      .L_update_w_j

    movq    -72(%rbp), %rdx         # w
    movsd   (%rdx,%r8,8), %xmm5
    movsd   -16(%rbp), %xmm6        # alpha
    mulsd   %xmm4, %xmm6
    addsd   %xmm6, %xmm5
    movsd   %xmm5, (%rdx,%r8,8)

    addq    %r10, %rsi              # advance to the next row
    incq    %r8
    cmpq    %r11, %r8
    jb      .L_update_w_i

    leave
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
