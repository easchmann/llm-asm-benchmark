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
    subq    $8, %rsp              # Keep stack aligned

    # Arguments:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # 16(%rbp) = w
    # 24(%rbp) = x
    # 32(%rbp) = y
    # 40(%rbp) = z

    movq    %rdi, %r10            # n -> r10
    movq    %rsi, %r11            # A -> r11
    movq    %rdx, %r12            # u1 -> r12
    movq    %rcx, %r13            # v1 -> r13
    movq    %r8,  %r14            # u2 -> r14
    movq    %r9,  %r15            # v2 -> r15

    movq    16(%rbp), %rbx        # w
    movq    24(%rbp), %rcx        # x
    movq    32(%rbp), %rdx        # y
    movq    40(%rbp), %rsi        # z

    # We'll need beta in xmm1, alpha in xmm0 later
    vmovsd  %xmm0, -8(%rbp)       # save alpha
    vmovsd  %xmm1, -16(%rbp)      # save beta

    # Step 1: update A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq    %r8, %r8              # i = 0
L_loop_i1:
    cmpq    %r10, %r8
    jge     L_step2

    movq    %r8, %r9
    imulq   %r10, %r9             # i*n
    movq    %r9, %rax             # base offset for A row

    vbroadcastsd (%r12,%r8,8), %ymm0   # u1[i]
    vbroadcastsd (%r14,%r8,8), %ymm1   # u2[i]

    xorq    %rcx, %rcx            # j = 0
L_loop_j1:
    cmpq    %r10, %rcx
    jge     L_next_i1

    vmovupd (%r11,%rax,8), %ymm2       # A[i*n+j]
    vmovupd (%r13,%rcx,8), %ymm3       # v1[j]
    vmovupd (%r15,%rcx,8), %ymm4       # v2[j]

    vmulpd  %ymm0, %ymm3, %ymm5
    vmulpd  %ymm1, %ymm4, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm5
    vaddpd  %ymm2, %ymm5, %ymm5

    vmovupd %ymm5, (%r11,%rax,8)

    addq    $4, %rcx
    addq    $4, %rax
    cmpq    %r10, %rcx
    jl      L_loop_j1

L_next_i1:
    incq    %r8
    jmp     L_loop_i1

L_step2:
    # Copy beta to ymm0
    vbroadcastsd -16(%rbp), %ymm0
    vmovapd %ymm0, %ymm7          # beta constant in ymm7

    # x[i] += beta * sum_j (A[j*n+i] * y[j])
    xorq    %r8, %r8              # i = 0
L_loop_i2:
    cmpq    %r10, %r8
    jge     L_step3

    vxorpd  %ymm0, %ymm0, %ymm0   # sum = 0
    xorq    %rcx, %rcx            # j = 0
L_loop_j2:
    cmpq    %r10, %rcx
    jge     L_end_j2

    # offset = j*n + i
    movq    %rcx, %rdx
    imulq   %r10, %rdx
    addq    %r8, %rdx

    vmovupd (%r11,%rdx,8), %ymm1   # A[j*n+i]
    vmovupd (%rsi,%rcx,8), %ymm2   # y[j]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    cmpq    %r10, %rcx
    jl      L_loop_j2
L_end_j2:
    vmulpd  %ymm7, %ymm0, %ymm0
    vmovupd (%rcx,%r8,8), %ymm1   # x[i] (we need to reload base)
    # Actually need to get x pointer; it's in %rcx but we clobbered it.
    # Restore from stack later.

    # For clarity, we'll reload x pointer:
    movq    24(%rbp), %rdx
    vmovupd (%rdx,%r8,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)

    incq    %r8
    jmp     L_loop_i2

L_step3:
    # x[i] += z[i]
    movq    24(%rbp), %rdx
    movq    40(%rbp), %rsi
    xorq    %r8, %r8
L_loop_i3:
    cmpq    %r10, %r8
    jge     L_step4

    vmovupd (%rdx,%r8,8), %ymm0
    vmovupd (%rsi,%r8,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rdx,%r8,8)

    addq    $4, %r8
    jmp     L_loop_i3

L_step4:
    # w[i] += alpha * sum_j (A[i*n+j] * x[j])
    vbroadcastsd -8(%rbp), %ymm6   # alpha

    movq    16(%rbp), %rbx        # w
    movq    24(%rbp), %rcx        # x
    movq    %r11, %rsi            # A

    xorq    %r8, %r8              # i = 0
L_loop_i4:
    cmpq    %r10, %r8
    jge     L_done

    vxorpd  %ymm0, %ymm0, %ymm0   # sum = 0
    movq    %r8, %r9
    imulq   %r10, %r9             # i*n
    xorq    %rdx, %rdx            # j = 0
L_loop_j4:
    cmpq    %r10, %rdx
    jge     L_end_j4

    vmovupd (%rsi,%r9,8), %ymm1    # A[i*n+j]
    vmovupd (%rcx,%rdx,8), %ymm2   # x[j]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rdx
    addq    $4, %r9
    jmp     L_loop_j4
L_end_j4:
    vmulpd  %ymm6, %ymm0, %ymm0
    vmovupd (%rbx,%r8,8), %ymm1
    vaddpd  %ymm0, %ymm1, %ymm0
    vmovupd %ymm0, (%rbx,%r8,8)

    incq    %r8
    jmp     L_loop_i4

L_done:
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
