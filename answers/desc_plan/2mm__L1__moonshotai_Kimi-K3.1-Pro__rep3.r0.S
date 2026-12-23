    .text
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $16, %rsp

    /* Save and broadcast alpha and beta before xmm0/xmm1 become accumulators. */
    vmovsd  %xmm0, -48(%rbp)
    vmovsd  %xmm1, -56(%rbp)
    vbroadcastsd -48(%rbp), %ymm14
    vbroadcastsd -56(%rbp), %ymm15

    movq    %r9, %rbx              /* A */
    movq    16(%rbp), %r12         /* B */
    movq    24(%rbp), %r13         /* C */
    movq    32(%rbp), %r14         /* D */
    movq    %r8, %r15              /* tmp */

    /* First pass: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]. */
    xorl    %r8d, %r8d             /* i = 0 */
.Lpass1_row:
    xorl    %r9d, %r9d             /* j = 0 */

.Lpass1_vector_test:
    leaq    4(%r9), %rax
    cmpq    %rsi, %rax
    jg      .Lpass1_scalar_test

    /* r11 = &A[i][0], rax = &B[0][j]. */
    movq    %r8, %r11
    imulq   %rdx, %r11
    leaq    (%rbx,%r11,8), %r11
    leaq    (%r12,%r9,8), %rax

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rdx, %r10             /* k = nk, counting down */
.Lpass1_vector_k:
    vbroadcastsd (%r11), %ymm2
    vmovupd (%rax), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %r11
    leaq    (%rax,%rsi,8), %rax    /* advance B by one row */
    decq    %r10
    jnz     .Lpass1_vector_k

    vmulpd  %ymm14, %ymm0, %ymm0

    /* Store tmp[i][j..j+3]. */
    movq    %r8, %r11
    imulq   %rsi, %r11
    addq    %r9, %r11
    vmovupd %ymm0, (%r15,%r11,8)

    addq    $4, %r9
    jmp     .Lpass1_vector_test

.Lpass1_scalar_test:
    cmpq    %rsi, %r9
    jge     .Lpass1_next_row

    movq    %r8, %r11
    imulq   %rdx, %r11
    leaq    (%rbx,%r11,8), %r11
    leaq    (%r12,%r9,8), %rax

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rdx, %r10
.Lpass1_scalar_k:
    vmovsd  (%r11), %xmm2
    vmulsd  (%rax), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r11
    leaq    (%rax,%rsi,8), %rax
    decq    %r10
    jnz     .Lpass1_scalar_k

    vmulsd  %xmm14, %xmm0, %xmm0

    movq    %r8, %r11
    imulq   %rsi, %r11
    addq    %r9, %r11
    vmovsd  %xmm0, (%r15,%r11,8)

    incq    %r9
    jmp     .Lpass1_scalar_test

.Lpass1_next_row:
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lpass1_row

    /* Second pass: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]. */
    xorl    %r8d, %r8d             /* i = 0 */
.Lpass2_row:
    xorl    %r9d, %r9d             /* j = 0 */

.Lpass2_vector_test:
    leaq    4(%r9), %rax
    cmpq    %rcx, %rax
    jg      .Lpass2_scalar_test

    /* r11 = &tmp[i][0], rax = &C[0][j]. */
    movq    %r8, %r11
    imulq   %rsi, %r11
    leaq    (%r15,%r11,8), %r11
    leaq    (%r13,%r9,8), %rax

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %rsi, %r10             /* reduction length is nj */
.Lpass2_vector_k:
    vbroadcastsd (%r11), %ymm2
    vmovupd (%rax), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %r11
    leaq    (%rax,%rcx,8), %rax    /* advance C by one row */
    decq    %r10
    jnz     .Lpass2_vector_k

    /* Load, scale, update, and store D[i][j..j+3]. */
    movq    %r8, %r11
    imulq   %rcx, %r11
    addq    %r9, %r11
    vmovupd (%r14,%r11,8), %ymm3
    vmulpd  %ymm15, %ymm3, %ymm3
    vaddpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%r11,8)

    addq    $4, %r9
    jmp     .Lpass2_vector_test

.Lpass2_scalar_test:
    cmpq    %rcx, %r9
    jge     .Lpass2_next_row

    movq    %r8, %r11
    imulq   %rsi, %r11
    leaq    (%r15,%r11,8), %r11
    leaq    (%r13,%r9,8), %rax

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %rsi, %r10
.Lpass2_scalar_k:
    vmovsd  (%r11), %xmm2
    vmulsd  (%rax), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %r11
    leaq    (%rax,%rcx,8), %rax
    decq    %r10
    jnz     .Lpass2_scalar_k

    movq    %r8, %r11
    imulq   %rcx, %r11
    addq    %r9, %r11
    vmovsd  (%r14,%r11,8), %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%r11,8)

    incq    %r9
    jmp     .Lpass2_scalar_test

.Lpass2_next_row:
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Lpass2_row

    vzeroupper
    addq    $16, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
    .size mm2, .-mm2

    .section .note.GNU-stack,"",@progbits
