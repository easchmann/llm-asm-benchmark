.text
.globl gemver
.type gemver, @function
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
    andq    $-4, %r15               /* vector bound: n & -4 */

    /* The low lanes still contain alpha and beta for scalar code. */
    vbroadcastsd %xmm0, %ymm0       /* alpha */
    vbroadcastsd %xmm1, %ymm1       /* beta */

    /*
     * 1. A[i,j] = (A[i,j] + u1[i] * v1[j]) + u2[i] * v2[j]
     */
    movq    %rsi, %r13              /* current row of A */
    xorl    %r14d, %r14d            /* i = 0 */

.L_update_A_row:
    vbroadcastsd (%rdx,%r14,8), %ymm2   /* u1[i] */
    vbroadcastsd (%r8,%r14,8), %ymm3    /* u2[i] */

    xorl    %eax, %eax              /* j = 0 */
    cmpq    %r15, %rax
    jae     .L_update_A_tail_test

.L_update_A_vector:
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
    jb      .L_update_A_vector

.L_update_A_tail_test:
    cmpq    %rdi, %rax
    jge     .L_update_A_next_row

.L_update_A_tail:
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
    jl      .L_update_A_tail

.L_update_A_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jl      .L_update_A_row

    /*
     * 2. x += beta * A^T * y
     *
     * Traverse updated A row by row.  For row r, every element x[c]
     * receives (beta * y[r]) * A[r,c].
     */
    movq    %rsi, %r13
    xorl    %r14d, %r14d            /* r = 0 */

.L_xAy_row:
    vbroadcastsd (%rbx,%r14,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2     /* beta * y[r] */

    xorl    %eax, %eax              /* c = 0 */
    cmpq    %r15, %rax
    jae     .L_xAy_tail_test

.L_xAy_vector:
    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  %ymm2, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)

    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .L_xAy_vector

.L_xAy_tail_test:
    cmpq    %rdi, %rax
    jge     .L_xAy_next_row

.L_xAy_tail:
    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .L_xAy_tail

.L_xAy_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jl      .L_xAy_row

    /*
     * 3. x[i] += z[i]
     */
    xorl    %eax, %eax
    cmpq    %r15, %rax
    jae     .L_add_z_tail_test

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
    jge     .L_w_setup

.L_add_z_tail:
    vmovsd  (%r11,%rax,8), %xmm2
    vaddsd  (%r12,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jl      .L_add_z_tail

    /*
     * 4. w[i] += alpha * dot(A[i,:], x)
     */
.L_w_setup:
    movq    %rsi, %r13
    xorl    %r14d, %r14d            /* i = 0 */

.L_w_row:
    vxorpd  %ymm2, %ymm2, %ymm2     /* four-lane dot-product accumulator */
    xorl    %eax, %eax              /* j = 0 */
    cmpq    %r15, %rax
    jae     .L_w_reduce

.L_w_vector:
    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    cmpq    %r15, %rax
    jb      .L_w_vector

.L_w_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2     /* low lane contains vector sum */

    cmpq    %rdi, %rax
    jge     .L_w_store

.L_w_tail:
    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  (%r11,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    cmpq    %rdi, %rax
    jl      .L_w_tail

.L_w_store:
    vmulsd  %xmm0, %xmm2, %xmm2     /* alpha * dot product */
    vmovsd  (%r10,%r14,8), %xmm3
    vaddsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%r10,%r14,8)

    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jl      .L_w_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
.section .note.GNU-stack,"",@progbits
