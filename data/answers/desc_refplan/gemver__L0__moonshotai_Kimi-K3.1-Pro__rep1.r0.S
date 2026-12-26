.text
.globl gemver
.type gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Load the stack arguments after the five pushes. */
    movq    48(%rsp), %r10          /* w */
    movq    56(%rsp), %r11          /* x */
    movq    64(%rsp), %rbx          /* y */
    movq    72(%rsp), %r12          /* z */

    movq    %rdi, %r15
    andq    $-4, %r15               /* n rounded down to a multiple of 4 */

    /*
     * A[i][j] = A[i][j] + u1[i]*v1[j] + u2[i]*v2[j]
     */
    movq    %rsi, %r13              /* current row of A */
    xorl    %r14d, %r14d            /* i */

.L_update_A_row:
    vbroadcastsd (%rdx,%r14,8), %ymm3
    vbroadcastsd (%r8,%r14,8), %ymm4
    xorl    %eax, %eax              /* j */

.L_update_A_vector_test:
    cmpq    %r15, %rax
    jae     .L_update_A_scalar_test

    vmovupd (%r13,%rax,8), %ymm5
    vmovupd (%rcx,%rax,8), %ymm6
    vmulpd  %ymm3, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5

    vmovupd (%r9,%rax,8), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5

    vmovupd %ymm5, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .L_update_A_vector_test

.L_update_A_scalar_test:
    cmpq    %rdi, %rax
    jae     .L_update_A_next_row

    vmovsd  (%r13,%rax,8), %xmm5
    vmovsd  (%rcx,%rax,8), %xmm6
    vmulsd  %xmm3, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5

    vmovsd  (%r9,%rax,8), %xmm6
    vmulsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5

    vmovsd  %xmm5, (%r13,%rax,8)
    incq    %rax
    jmp     .L_update_A_scalar_test

.L_update_A_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jl      .L_update_A_row

    /*
     * Process A one row at a time:
     * t = beta*y[row]
     * x[col] += t*A[row][col]
     */
    movq    %rsi, %r13
    xorl    %r14d, %r14d            /* row */

.L_update_x_row:
    vmulsd  (%rbx,%r14,8), %xmm1, %xmm3

    /* Duplicate the scalar t into all four lanes, using AVX only. */
    vunpcklpd %xmm3, %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3

    xorl    %eax, %eax              /* col */

.L_update_x_vector_test:
    cmpq    %r15, %rax
    jae     .L_update_x_scalar_test

    vmovupd (%r11,%rax,8), %ymm4
    vmovupd (%r13,%rax,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_update_x_vector_test

.L_update_x_scalar_test:
    cmpq    %rdi, %rax
    jae     .L_update_x_next_row

    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  %xmm3, %xmm4, %xmm4
    vmovsd  (%r11,%rax,8), %xmm5
    vaddsd  %xmm4, %xmm5, %xmm5
    vmovsd  %xmm5, (%r11,%rax,8)

    incq    %rax
    jmp     .L_update_x_scalar_test

.L_update_x_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jl      .L_update_x_row

    /*
     * x[i] += z[i]
     */
    xorl    %eax, %eax

.L_add_z_vector_test:
    cmpq    %r15, %rax
    jae     .L_add_z_scalar_test

    vmovupd (%r11,%rax,8), %ymm3
    vaddpd  (%r12,%rax,8), %ymm3, %ymm3
    vmovupd %ymm3, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .L_add_z_vector_test

.L_add_z_scalar_test:
    cmpq    %rdi, %rax
    jae     .L_add_z_done

    vmovsd  (%r11,%rax,8), %xmm3
    vaddsd  (%r12,%rax,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rax,8)

    incq    %rax
    jmp     .L_add_z_scalar_test

.L_add_z_done:
    /*
     * For each row, form d = dot(A[row], x), then:
     * w[row] += alpha*d
     */
    movq    %rsi, %r13
    xorl    %r14d, %r14d            /* row */

.L_update_w_row:
    vxorpd  %ymm3, %ymm3, %ymm3     /* four partial dot-product sums */
    xorl    %eax, %eax              /* col */

.L_update_w_vector_test:
    cmpq    %r15, %rax
    jae     .L_update_w_reduce

    vmovupd (%r13,%rax,8), %ymm4
    vmulpd  (%r11,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $4, %rax
    jmp     .L_update_w_vector_test

.L_update_w_reduce:
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

.L_update_w_scalar_test:
    cmpq    %rdi, %rax
    jae     .L_update_w_store

    vmovsd  (%r13,%rax,8), %xmm4
    vmulsd  (%r11,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3

    incq    %rax
    jmp     .L_update_w_scalar_test

.L_update_w_store:
    vmulsd  %xmm0, %xmm3, %xmm3
    vaddsd  (%r10,%r14,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r14,8)

    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jl      .L_update_w_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
.section .note.GNU-stack,"",@progbits
