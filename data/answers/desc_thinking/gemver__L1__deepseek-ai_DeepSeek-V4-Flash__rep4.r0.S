    .text
    .globl  gemver
    .type   gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#            const double *u1, const double *v1,
#            const double *u2, const double *v2,
#            double *w, double *x,
#            const double *y, const double *z)

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $8, %rsp

    # Arguments:
    # rdi = n
    # xmm0 = alpha, xmm1 = beta
    # rsi = A
    # rdx = u1
    # rcx = v1
    # r8  = u2
    # r9  = v2
    # Stack: w, x, y, z at 16(%rbp), 24(%rbp), 32(%rbp), 40(%rbp)

    movq    %rdi, %r10          # r10 = n
    movq    %rsi, %r11          # r11 = A
    movq    %rdx, %r12          # r12 = u1
    movq    %rcx, %r13          # r13 = v1
    movq    %r8,  %r14          # r14 = u2
    movq    %r9,  %r15          # r15 = v2

    movq    16(%rbp), %rbx      # rbx = w
    movq    24(%rbp), %rcx      # rcx = x
    movq    32(%rbp), %rdx      # rdx = y
    movq    40(%rbp), %rsi      # rsi = z

    # Step 1: Update A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
    xorq    %r8, %r8            # i = 0
.L_row_loop:
    cmpq    %r10, %r8
    jge     .L_row_done

    vmovsd  (%r12,%r8,8), %xmm2     # u1[i]
    vmovsd  (%r14,%r8,8), %xmm3     # u2[i]

    xorq    %r9, %r9            # j = 0
.L_col_loop:
    cmpq    %r10, %r9
    jge     .L_col_done

    # index = i*n + j
    movq    %r8, %rax
    imulq   %r10, %rax
    addq    %r9, %rax
    leaq    (%r11,%rax,8), %rax   # &A[i*n+j]

    vmovsd  (%r13,%r9,8), %xmm4   # v1[j]
    vmovsd  (%r15,%r9,8), %xmm5   # v2[j]

    vmulpd  %xmm2, %xmm4, %xmm6
    vmulpd  %xmm3, %xmm5, %xmm7
    vaddpd  %xmm6, %xmm7, %xmm6
    vaddpd  (%rax), %xmm6, %xmm6
    vmovsd  %xmm6, (%rax)

    incq    %r9
    jmp     .L_col_loop
.L_col_done:

    incq    %r8
    jmp     .L_row_loop
.L_row_done:

    # Step 2: x[i] += beta * sum_j A[j][i] * y[j]
    # We'll compute sum over j for each i using column access.
    xorq    %r8, %r8            # i = 0
.L_x_loop:
    cmpq    %r10, %r8
    jge     .L_x_done

    vxorpd  %xmm6, %xmm6, %xmm6   # sum = 0.0
    xorq    %r9, %r9              # j = 0
.L_xsum_loop:
    cmpq    %r10, %r9
    jge     .L_xsum_done

    # A[j*n + i]
    movq    %r9, %rax
    imulq   %r10, %rax
    addq    %r8, %rax
    vmovsd  (%r11,%rax,8), %xmm4   # A[j][i]
    vmovsd  (%rdx,%r9,8), %xmm5    # y[j]
    vmulpd  %xmm4, %xmm5, %xmm4
    vaddpd  %xmm4, %xmm6, %xmm6

    incq    %r9
    jmp     .L_xsum_loop
.L_xsum_done:

    vmovsd  (%rcx,%r8,8), %xmm4
    vmulpd  %xmm1, %xmm6, %xmm6
    vaddpd  %xmm4, %xmm6, %xmm4
    vmovsd  %xmm4, (%rcx,%r8,8)

    incq    %r8
    jmp     .L_x_loop
.L_x_done:

    # Step 3: x[i] += z[i]
    xorq    %r8, %r8
.L_z_loop:
    cmpq    %r10, %r8
    jge     .L_z_done
    vmovsd  (%rsi,%r8,8), %xmm4
    vaddpd  (%rcx,%r8,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%r8,8)
    incq    %r8
    jmp     .L_z_loop
.L_z_done:

    # Step 4: w[i] += alpha * sum_j A[i][j] * x[j]
    xorq    %r8, %r8            # i = 0
.L_w_loop:
    cmpq    %r10, %r8
    jge     .L_w_done

    vxorpd  %xmm6, %xmm6, %xmm6   # sum = 0.0
    xorq    %r9, %r9              # j = 0
.L_wsum_loop:
    cmpq    %r10, %r9
    jge     .L_wsum_done

    # A[i*n + j]
    movq    %r8, %rax
    imulq   %r10, %rax
    addq    %r9, %rax
    vmovsd  (%r11,%rax,8), %xmm4   # A[i][j]
    vmovsd  (%rcx,%r9,8), %xmm5    # x[j]
    vmulpd  %xmm4, %xmm5, %xmm4
    vaddpd  %xmm4, %xmm6, %xmm6

    incq    %r9
    jmp     .L_wsum_loop
.L_wsum_done:

    vmovsd  (%rbx,%r8,8), %xmm4
    vmulpd  %xmm0, %xmm6, %xmm6
    vaddpd  %xmm4, %xmm6, %xmm4
    vmovsd  %xmm4, (%rbx,%r8,8)

    incq    %r8
    jmp     .L_w_loop
.L_w_done:

    addq    $8, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size   gemver, .-gemver
