    .text
    .globl  gemver
    .type   gemver, @function
gemver:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Stack arguments after the five pushes. */
    movq    48(%rsp), %r10          /* w */
    movq    56(%rsp), %r11          /* x */
    movq    64(%rsp), %rbx          /* y */
    movq    72(%rsp), %r12          /* z */

    movq    %rdi, %r15
    andq    $-4, %r15               /* number of columns in vector part */

    /*
     * Step 1:
     * A[i][j] = (A[i][j] + u1[i] * v1[j]) + u2[i] * v2[j].
     */
    movq    %rsi, %r13
    xorl    %r14d, %r14d
.Lgemver_a_rows:
    vbroadcastsd (%rdx,%r14,8), %ymm2
    vbroadcastsd (%r8,%r14,8), %ymm3
    xorl    %eax, %eax

    cmpq    %r15, %rax
    jae     .Lgemver_a_tail
.Lgemver_a_vector:
    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    vmovupd (%r9,%rax,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r13,%rax,8)

    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lgemver_a_vector

.Lgemver_a_tail:
    cmpq    %rdi, %rax
    jae     .Lgemver_a_row_done
.Lgemver_a_scalar:
    vmovsd  (%r13,%rax,8), %xmm4
    vmovsd  (%rcx,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r13,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lgemver_a_scalar

.Lgemver_a_row_done:
    /* rax == n here, so this advances by 8*n bytes. */
    leaq    (%r13,%rax,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Lgemver_a_rows

    /*
     * Step 2:
     * For each row r, x[c] += (beta * y[r]) * A[r][c].
     * This accumulates beta * A^T * y into x.
     */
    movq    %rsi, %r13
    xorl    %r14d, %r14d
.Lgemver_x_rows:
    vmovsd  (%rbx,%r14,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2     /* xmm2 = beta * y[r] */

    /* Duplicate the scalar into all four lanes using AVX instructions. */
    vmovddup %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2

    xorl    %eax, %eax
    cmpq    %r15, %rax
    jae     .Lgemver_x_tail
.Lgemver_x_vector:
    vmovupd (%r13,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)

    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lgemver_x_vector

.Lgemver_x_tail:
    cmpq    %rdi, %rax
    jae     .Lgemver_x_row_done
.Lgemver_x_scalar:
    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lgemver_x_scalar

.Lgemver_x_row_done:
    leaq    (%r13,%rax,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Lgemver_x_rows

    /* Step 3: x[c] += z[c]. */
    xorl    %eax, %eax
    cmpq    %r15, %rax
    jae     .Lgemver_z_tail
.Lgemver_z_vector:
    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)

    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lgemver_z_vector

.Lgemver_z_tail:
    cmpq    %rdi, %rax
    jae     .Lgemver_z_done
.Lgemver_z_scalar:
    vmovsd  (%r11,%rax,8), %xmm2
    vmovsd  (%r12,%rax,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lgemver_z_scalar

.Lgemver_z_done:
    /*
     * Step 4:
     * w[i] += alpha * dot(A[i][:], x[:]).
     */
    movq    %rsi, %r13
    xorl    %r14d, %r14d
.Lgemver_w_rows:
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax

    cmpq    %r15, %rax
    jae     .Lgemver_dot_reduce
.Lgemver_dot_vector:
    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .Lgemver_dot_vector

.Lgemver_dot_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vpermilpd $1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lgemver_dot_tail:
    cmpq    %rdi, %rax
    jae     .Lgemver_dot_done
.Lgemver_dot_scalar:
    vmovsd  (%r13,%rax,8), %xmm3
    vmovsd  (%r11,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lgemver_dot_scalar

.Lgemver_dot_done:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r10,%r14,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%r14,8)

    leaq    (%r13,%rax,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Lgemver_w_rows

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

    .size   gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
