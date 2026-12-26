    .text
    .globl gemver
    .type gemver, @function

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Save arguments that remain live across the whole computation.
    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # A
    movq    %rdx, %r14              # u1
    movq    %rcx, %r15              # v1
    movq    %r8,  %rbx              # u2
    movq    %r9,  -48(%rbp)         # v2

    # Stack arguments: 16(%rbp)=w, 24(%rbp)=x,
    #                  32(%rbp)=y, 40(%rbp)=z.
    # alpha remains in xmm0 and beta in xmm1.

    movq    %r12, %rdi
    andq    $-4, %rdi               # largest multiple of 4 <= n
    movq    %r12, %rsi
    shlq    $3, %rsi                # row stride in bytes

    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorl    %r8d, %r8d              # i
    movq    -48(%rbp), %r11         # v2

.Lupdate_row:
    cmpq    %r12, %r8
    jae     .Lupdate_done

    movq    %r8, %rax
    imulq   %r12, %rax
    leaq    (%r13,%rax,8), %r10     # &A[i][0]

    vbroadcastsd (%r14,%r8,8), %ymm2
    vbroadcastsd (%rbx,%r8,8), %ymm3

    xorl    %r9d, %r9d              # j

.Lupdate_vector:
    cmpq    %rdi, %r9
    jae     .Lupdate_tail

    vmovupd (%r10,%r9,8), %ymm4
    vmovupd (%r15,%r9,8), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    vmovupd (%r11,%r9,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    vmovupd %ymm4, (%r10,%r9,8)
    addq    $4, %r9
    jmp     .Lupdate_vector

.Lupdate_tail:
    cmpq    %r12, %r9
    jae     .Lupdate_next_row

    vmovsd  (%r10,%r9,8), %xmm4
    vmovsd  (%r15,%r9,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    vmovsd  (%r11,%r9,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    vmovsd  %xmm4, (%r10,%r9,8)
    incq    %r9
    jmp     .Lupdate_tail

.Lupdate_next_row:
    incq    %r8
    jmp     .Lupdate_row

.Lupdate_done:
    # x[i] += beta * sum_j A[j][i]*y[j].
    # Four columns are accumulated simultaneously in separate vector lanes.
    movq    24(%rbp), %rcx          # x
    movq    32(%rbp), %rdx          # y
    xorl    %r8d, %r8d              # i

.Lx_vector_outer:
    cmpq    %rdi, %r8
    jae     .Lx_scalar_outer

    vxorpd  %ymm2, %ymm2, %ymm2     # four column sums
    leaq    (%r13,%r8,8), %r10      # &A[0][i]
    movq    %rdx, %r11              # &y[0]
    xorl    %r9d, %r9d              # j

.Lx_vector_inner:
    cmpq    %r12, %r9
    jae     .Lx_vector_finish

    vmovupd (%r10), %ymm3           # A[j][i..i+3]
    vbroadcastsd (%r11), %ymm4      # y[j]
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    %rsi, %r10
    addq    $8, %r11
    incq    %r9
    jmp     .Lx_vector_inner

.Lx_vector_finish:
    vbroadcastsd %xmm1, %ymm3       # beta
    vmulpd  %ymm3, %ymm2, %ymm2
    vmovupd (%rcx,%r8,8), %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%r8,8)

    addq    $4, %r8
    jmp     .Lx_vector_outer

.Lx_scalar_outer:
    cmpq    %r12, %r8
    jae     .Lx_done

    vxorpd  %xmm2, %xmm2, %xmm2
    leaq    (%r13,%r8,8), %r10
    movq    %rdx, %r11
    xorl    %r9d, %r9d

.Lx_scalar_inner:
    cmpq    %r12, %r9
    jae     .Lx_scalar_finish

    vmovsd  (%r10), %xmm3
    vmulsd  (%r11), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    addq    %rsi, %r10
    addq    $8, %r11
    incq    %r9
    jmp     .Lx_scalar_inner

.Lx_scalar_finish:
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rcx,%r8,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r8,8)

    incq    %r8
    jmp     .Lx_scalar_outer

.Lx_done:
    # x[i] += z[i]
    movq    24(%rbp), %rcx          # x
    movq    40(%rbp), %rdx          # z
    xorl    %r8d, %r8d

.Lz_vector:
    cmpq    %rdi, %r8
    jae     .Lz_tail

    vmovupd (%rcx,%r8,8), %ymm2
    vmovupd (%rdx,%r8,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%r8,8)

    addq    $4, %r8
    jmp     .Lz_vector

.Lz_tail:
    cmpq    %r12, %r8
    jae     .Lz_done

    vmovsd  (%rcx,%r8,8), %xmm2
    vaddsd  (%rdx,%r8,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r8,8)

    incq    %r8
    jmp     .Lz_tail

.Lz_done:
    # w[i] += alpha * sum_j A[i][j]*x[j]
    movq    16(%rbp), %rcx          # w
    movq    24(%rbp), %rdx          # x
    movq    %r13, %r10              # current row of A
    xorl    %r8d, %r8d              # i

.Lw_row:
    cmpq    %r12, %r8
    jae     .Lw_done

    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %r9d, %r9d              # j

.Lw_vector:
    cmpq    %rdi, %r9
    jae     .Lw_reduce

    vmovupd (%r10,%r9,8), %ymm3
    vmovupd (%rdx,%r9,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %r9
    jmp     .Lw_vector

.Lw_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lw_tail:
    cmpq    %r12, %r9
    jae     .Lw_finish

    vmovsd  (%r10,%r9,8), %xmm3
    vmulsd  (%rdx,%r9,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %r9
    jmp     .Lw_tail

.Lw_finish:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rcx,%r8,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r8,8)

    incq    %r8
    addq    %rsi, %r10
    jmp     .Lw_row

.Lw_done:
    vzeroupper

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
