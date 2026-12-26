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
    subq    $24, %rsp

    # Persistent arguments.
    movq    %rdi, %r12              # n
    movq    %rsi, %r13              # A
    movq    %rdx, %r14              # u1
    movq    %rcx, %r15              # v1
    movq    %r8,  %rbx              # u2
    movq    %r9,  -48(%rbp)         # v2
    vmovsd  %xmm0, -56(%rbp)        # alpha
    vmovsd  %xmm1, -64(%rbp)        # beta

    # Stack arguments: 16(%rbp)=w, 24(%rbp)=x,
    #                  32(%rbp)=y, 40(%rbp)=z.

    # ------------------------------------------------------------------
    # A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ------------------------------------------------------------------
    movq    %r12, %rcx
    andq    $-4, %rcx               # largest multiple of 4 <= n
    xorl    %r10d, %r10d            # i = 0
    movq    %r13, %r11              # current row of A

.L_A_row:
    cmpq    %r12, %r10
    jge     .L_A_done

    vbroadcastsd (%r14,%r10,8), %ymm2   # u1[i]
    vbroadcastsd (%rbx,%r10,8), %ymm3   # u2[i]
    movq    -48(%rbp), %r9              # v2
    xorl    %r8d, %r8d                  # j = 0

.L_A_vector:
    cmpq    %rcx, %r8
    jae     .L_A_scalar

    vmovupd (%r11,%r8,8), %ymm0
    vmovupd (%r15,%r8,8), %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd (%r9,%r8,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%r8,8)

    addq    $4, %r8
    jmp     .L_A_vector

.L_A_scalar:
    cmpq    %r12, %r8
    jge     .L_A_next_row

    vmovsd  (%r11,%r8,8), %xmm0
    vmovsd  (%r15,%r8,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  (%r9,%r8,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%r8,8)

    incq    %r8
    jmp     .L_A_scalar

.L_A_next_row:
    leaq    (%r11,%r12,8), %r11
    incq    %r10
    jmp     .L_A_row

.L_A_done:

    # ------------------------------------------------------------------
    # x[i] += beta * sum_j A[j][i]*y[j], followed by x[i] += z[i].
    # Four columns are accumulated together; the j loop remains ordered.
    # ------------------------------------------------------------------
    movq    24(%rbp), %r14          # x
    movq    40(%rbp), %r15          # z
    movq    32(%rbp), %r9           # y
    vbroadcastsd -64(%rbp), %ymm3   # beta

    movq    %r12, %rcx
    andq    $-4, %rcx
    xorl    %r10d, %r10d            # i = 0

.L_x_vector_outer:
    cmpq    %rcx, %r10
    jae     .L_x_scalar_outer

    vxorpd  %ymm0, %ymm0, %ymm0     # four column sums
    xorl    %r8d, %r8d              # j = 0
    movq    %r13, %r11              # A row j

.L_x_vector_inner:
    cmpq    %r12, %r8
    jge     .L_x_vector_finish

    vbroadcastsd (%r9,%r8,8), %ymm2 # y[j]
    vmovupd (%r11,%r10,8), %ymm1    # A[j][i..i+3]
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    leaq    (%r11,%r12,8), %r11
    incq    %r8
    jmp     .L_x_vector_inner

.L_x_vector_finish:
    vmulpd  %ymm3, %ymm0, %ymm0
    vmovupd (%r14,%r10,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd (%r15,%r10,8), %ymm0
    vaddpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%r14,%r10,8)

    addq    $4, %r10
    jmp     .L_x_vector_outer

.L_x_scalar_outer:
    cmpq    %r12, %r10
    jge     .L_x_done

    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %r8d, %r8d              # j = 0
    movq    %r13, %r11

.L_x_scalar_inner:
    cmpq    %r12, %r8
    jge     .L_x_scalar_finish

    vmovsd  (%r11,%r10,8), %xmm1
    vmovsd  (%r9,%r8,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    leaq    (%r11,%r12,8), %r11
    incq    %r8
    jmp     .L_x_scalar_inner

.L_x_scalar_finish:
    vmulsd  -64(%rbp), %xmm0, %xmm0
    vmovsd  (%r14,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  (%r15,%r10,8), %xmm0
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%r10,8)

    incq    %r10
    jmp     .L_x_scalar_outer

.L_x_done:

    # ------------------------------------------------------------------
    # w[i] += alpha * sum_j A[i][j]*x[j]
    # ------------------------------------------------------------------
    movq    16(%rbp), %r15          # w; r14 still holds x
    movq    %r12, %rcx
    andq    $-4, %rcx
    xorl    %r10d, %r10d            # i = 0
    movq    %r13, %r11              # current row of A

.L_w_row:
    cmpq    %r12, %r10
    jge     .L_w_done

    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r8d, %r8d              # j = 0

.L_w_vector:
    cmpq    %rcx, %r8
    jae     .L_w_reduce

    vmovupd (%r11,%r8,8), %ymm1
    vmovupd (%r14,%r8,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r8
    jmp     .L_w_vector

.L_w_reduce:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.L_w_scalar:
    cmpq    %r12, %r8
    jge     .L_w_finish

    vmovsd  (%r11,%r8,8), %xmm1
    vmovsd  (%r14,%r8,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %r8
    jmp     .L_w_scalar

.L_w_finish:
    vmulsd  -56(%rbp), %xmm0, %xmm0
    vmovsd  (%r15,%r10,8), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%r10,8)

    leaq    (%r11,%r12,8), %r11
    incq    %r10
    jmp     .L_w_row

.L_w_done:
    vzeroupper
    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
.section .note.GNU-stack,"",@progbits
