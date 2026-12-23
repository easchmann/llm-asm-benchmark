.text
.globl gemver
.type gemver, @function

gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    48(%rsp), %r10        # w
    movq    56(%rsp), %r11        # x
    movq    64(%rsp), %rbx        # y
    movq    72(%rsp), %r12        # z

    movq    %rdi, %r15
    andq    $-4, %r15             # number of columns in the vector part

    # A[i,j] = (A[i,j] + u1[i]*v1[j]) + u2[i]*v2[j]
    movq    %rsi, %r13
    xorl    %r14d, %r14d

.L_update_A_row:
    vbroadcastsd (%rdx,%r14,8), %ymm3
    vbroadcastsd (%r8,%r14,8), %ymm4
    xorl    %eax, %eax

    testq   %r15, %r15
    je      .L_update_A_tail_test

.L_update_A_vector:
    vmovupd (%r13,%rax,8), %ymm2
    vmovupd (%rcx,%rax,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd (%r9,%rax,8), %ymm5
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    vmovupd %ymm2, (%r13,%rax,8)
    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .L_update_A_vector

.L_update_A_tail_test:
    cmpq    %rdi, %rax
    jae     .L_update_A_next_row

    vmovsd  (%r13,%rax,8), %xmm2
    vmovsd  (%rcx,%rax,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm4, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2

    vmovsd  %xmm2, (%r13,%rax,8)
    incq    %rax
    jmp     .L_update_A_tail_test

.L_update_A_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jb      .L_update_A_row

    # Process A one row at a time:
    # t = beta*y[row], then x[column] += t*A[row,column].
    vbroadcastsd %xmm1, %ymm6
    movq    %rsi, %r13
    xorl    %r14d, %r14d

.L_update_x_row:
    vbroadcastsd (%rbx,%r14,8), %ymm3
    vmulpd  %ymm6, %ymm3, %ymm3
    xorl    %eax, %eax

    testq   %r15, %r15
    je      .L_update_x_tail_test

.L_update_x_vector:
    vmovupd (%r13,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm3, %ymm4
    vmovupd (%r11,%rax,8), %ymm5
    vaddpd  %ymm4, %ymm5, %ymm5
    vmovupd %ymm5, (%r11,%rax,8)

    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .L_update_x_vector

.L_update_x_tail_test:
    cmpq    %rdi, %rax
    jae     .L_update_x_next_row

    vmovsd  (%r13,%rax,8), %xmm2
    vmulsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)

    incq    %rax
    jmp     .L_update_x_tail_test

.L_update_x_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jb      .L_update_x_row

    # x[i] += z[i]
    xorl    %eax, %eax
    testq   %r15, %r15
    je      .L_add_z_tail_test

.L_add_z_vector:
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)

    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .L_add_z_vector

.L_add_z_tail_test:
    cmpq    %rdi, %rax
    jae     .L_add_z_done

    vmovsd  (%r11,%rax,8), %xmm2
    vmovsd  (%r12,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)

    incq    %rax
    jmp     .L_add_z_tail_test

.L_add_z_done:
    # For each row, form dot(A[row,:], x), then
    # w[row] += alpha*dot.
    movq    %rsi, %r13
    xorl    %r14d, %r14d

.L_update_w_row:
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax

    testq   %r15, %r15
    je      .L_dot_reduce

.L_dot_vector:
    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .L_dot_vector

.L_dot_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.L_dot_tail_test:
    cmpq    %rdi, %rax
    jae     .L_dot_finished

    vmovsd  (%r13,%rax,8), %xmm3
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .L_dot_tail_test

.L_dot_finished:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r10,%r14,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%r14,8)

    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jb      .L_update_w_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
.section .note.GNU-stack,"",@progbits
