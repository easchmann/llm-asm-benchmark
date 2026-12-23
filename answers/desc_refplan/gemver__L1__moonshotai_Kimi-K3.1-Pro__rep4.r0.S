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
    andq    $-4, %r15               /* r15 = n rounded down to a multiple of 4 */

    /*
     * 1. A[i][j] += u1[i] * v1[j] + u2[i] * v2[j]
     */
    xorl    %r14d, %r14d            /* i */
    movq    %rsi, %r13              /* current row of A */

.Lupdate_A_row:
    vbroadcastsd (%rdx,%r14,8), %ymm2   /* u1[i] */
    vbroadcastsd (%r8,%r14,8), %ymm3    /* u2[i] */
    xorl    %eax, %eax                  /* j */

.Lupdate_A_vector:
    cmpq    %r15, %rax
    jae     .Lupdate_A_tail

    vmovupd (%r13,%rax,8), %ymm4
    vmovupd (%rcx,%rax,8), %ymm5
    vmulpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    vmovupd (%r9,%rax,8), %ymm5
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4

    vmovupd %ymm4, (%r13,%rax,8)
    addq    $4, %rax
    jmp     .Lupdate_A_vector

.Lupdate_A_tail:
    cmpq    %rdi, %rax
    jae     .Lupdate_A_next_row

    vmovsd  (%r13,%rax,8), %xmm4
    vmovsd  (%rcx,%rax,8), %xmm5
    vmulsd  %xmm2, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4

    vmovsd  %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .Lupdate_A_tail

.Lupdate_A_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Lupdate_A_row

    /*
     * 2. x[c] += beta * A[r][c] * y[r], accumulating row by row.
     *    This computes x += beta * A^T * y using the updated A.
     */
    xorl    %r14d, %r14d            /* r */
    movq    %rsi, %r13

.Lupdate_x_row:
    vmovsd  (%rbx,%r14,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2     /* t = beta * y[r] */

    /* Broadcast t while retaining it in the low lane of xmm2. */
    vunpcklpd %xmm2, %xmm2, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm2

    xorl    %eax, %eax              /* c */

.Lupdate_x_vector:
    cmpq    %r15, %rax
    jae     .Lupdate_x_tail

    vmovupd (%r13,%rax,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .Lupdate_x_vector

.Lupdate_x_tail:
    cmpq    %rdi, %rax
    jae     .Lupdate_x_next_row

    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)

    incq    %rax
    jmp     .Lupdate_x_tail

.Lupdate_x_next_row:
    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Lupdate_x_row

    /*
     * 3. x[i] += z[i]
     */
    xorl    %eax, %eax

.Ladd_z_vector:
    cmpq    %r15, %rax
    jae     .Ladd_z_tail

    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .Ladd_z_vector

.Ladd_z_tail:
    cmpq    %rdi, %rax
    jae     .Ladd_z_done

    vmovsd  (%r11,%rax,8), %xmm2
    vaddsd  (%r12,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r11,%rax,8)

    incq    %rax
    jmp     .Ladd_z_tail

.Ladd_z_done:
    /*
     * 4. w[i] += alpha * dot(A[i][:], x)
     */
    xorl    %r14d, %r14d            /* i */
    movq    %rsi, %r13

.Lupdate_w_row:
    vxorpd  %ymm2, %ymm2, %ymm2     /* vector dot-product accumulator */
    xorl    %eax, %eax              /* j */

.Ldot_vector:
    cmpq    %r15, %rax
    jae     .Ldot_reduce

    vmovupd (%r13,%rax,8), %ymm3
    vmovupd (%r11,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Ldot_vector

.Ldot_reduce:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2     /* low lane holds the vector partial sum */

.Ldot_tail:
    cmpq    %rdi, %rax
    jae     .Ldot_done

    vmovsd  (%r13,%rax,8), %xmm3
    vmulsd  (%r11,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .Ldot_tail

.Ldot_done:
    vmulsd  %xmm0, %xmm2, %xmm2
    vaddsd  (%r10,%r14,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r10,%r14,8)

    leaq    (%r13,%rdi,8), %r13
    incq    %r14
    cmpq    %rdi, %r14
    jb      .Lupdate_w_row

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret

.size gemver, .-gemver
.section .note.GNU-stack,"",@progbits
