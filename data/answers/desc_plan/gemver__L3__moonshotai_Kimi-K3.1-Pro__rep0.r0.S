    .text
    .globl gemver
    .type gemver, @function
gemver:
    /* Preserve callee-saved registers and load stack arguments. */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r12          /* w */
    movq    64(%rsp), %r13          /* x */
    movq    72(%rsp), %r14          /* y */
    movq    80(%rsp), %r15          /* z */

    leaq    (,%rdi,8), %rbx         /* row stride: 8*n bytes */
    movq    %rdi, %rbp
    andq    $-4, %rbp               /* n4 = n rounded down to a multiple of 4 */

    /*
     * Phase 1:
     * A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
     */
    xorl    %r10d, %r10d            /* i = 0 */
    movq    %rsi, %r11              /* current A row */

.Lphase1_row:
    vbroadcastsd (%rdx,%r10,8), %ymm2
    vbroadcastsd (%r8,%r10,8), %ymm3
    xorl    %eax, %eax              /* j = 0 */

.Lphase1_vector_test:
    cmpq    %rbp, %rax
    jae     .Lphase1_tail_test

    vmovupd (%rcx,%rax,8), %ymm4
    vmovupd (%r9,%rax,8), %ymm5
    vmovupd (%r11,%rax,8), %ymm6

    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6

    vmovupd %ymm6, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lphase1_vector_test

.Lphase1_tail_test:
    cmpq    %rdi, %rax
    jae     .Lphase1_next_row

    vmovsd  (%rcx,%rax,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vmovsd  (%r11,%rax,8), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r11,%rax,8)

    incq    %rax
    jmp     .Lphase1_tail_test

.Lphase1_next_row:
    incq    %r10
    addq    %rbx, %r11
    cmpq    %rdi, %r10
    jb      .Lphase1_row

    /*
     * Phase 2:
     * x[i] += z[i] + beta * sum_j A[j,i]*y[j]
     * Vectorize over four adjacent output columns.
     */
    vbroadcastsd %xmm1, %ymm7       /* beta in all four lanes */
    xorl    %r10d, %r10d            /* output column i = 0 */

.Lphase2_vector_test:
    cmpq    %rbp, %r10
    jae     .Lphase2_scalar_test

    vxorpd  %ymm2, %ymm2, %ymm2     /* four dot-product accumulators */
    xorl    %r11d, %r11d            /* j = 0 */
    leaq    (%rsi,%r10,8), %rax     /* &A[0,i] */

.Lphase2_vector_inner:
    vmovupd (%rax), %ymm3
    vbroadcastsd (%r14,%r11,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    %rbx, %rax              /* same columns in the next row */
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lphase2_vector_inner

    vmulpd  %ymm7, %ymm2, %ymm2
    vmovupd (%r13,%r10,8), %ymm3
    vmovupd (%r15,%r10,8), %ymm4
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm4, %ymm2, %ymm2
    vmovupd %ymm2, (%r13,%r10,8)

    addq    $4, %r10
    jmp     .Lphase2_vector_test

.Lphase2_scalar_test:
    cmpq    %rdi, %r10
    jae     .Lphase2_done

    vxorpd  %xmm2, %xmm2, %xmm2     /* scalar dot product */
    xorl    %r11d, %r11d            /* j = 0 */
    leaq    (%rsi,%r10,8), %rax     /* &A[0,i] */

.Lphase2_scalar_inner:
    vmovsd  (%rax), %xmm3
    vmulsd  (%r14,%r11,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    addq    %rbx, %rax
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lphase2_scalar_inner

    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%r13,%r10,8), %xmm3
    vmovsd  (%r15,%r10,8), %xmm4
    vaddsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm4, %xmm2, %xmm2
    vmovsd  %xmm2, (%r13,%r10,8)

    incq    %r10
    jmp     .Lphase2_scalar_test

.Lphase2_done:
    /*
     * Phase 3:
     * w[i] += alpha * sum_j A[i,j]*x[j]
     */
    xorl    %r10d, %r10d            /* i = 0 */
    movq    %rsi, %r11              /* current A row */

.Lphase3_row:
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax              /* j = 0 */

.Lphase3_vector_test:
    cmpq    %rbp, %rax
    jae     .Lphase3_reduce

    vmovupd (%r11,%rax,8), %ymm3
    vmovupd (%r13,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2

    addq    $4, %rax
    jmp     .Lphase3_vector_test

.Lphase3_reduce:
    /* Reduce four vector lanes to the scalar accumulator in xmm2. */
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

.Lphase3_tail_test:
    cmpq    %rdi, %rax
    jae     .Lphase3_finish_row

    vmovsd  (%r11,%rax,8), %xmm3
    vmulsd  (%r13,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2

    incq    %rax
    jmp     .Lphase3_tail_test

.Lphase3_finish_row:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%r12,%r10,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%r10,8)

    incq    %r10
    addq    %rbx, %r11
    cmpq    %rdi, %r10
    jb      .Lphase3_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
