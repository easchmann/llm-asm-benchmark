    .text
    .globl  mm2
    .type   mm2, @function
mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /*
     * r12 = ni, r13 = nj, r14 = nk, r15 = nl
     * r8  = current tmp row, later reset for the second product
     * r9  = current A row, later current D row
     * r10 = B, r11 = C, rbx = original tmp pointer
     * rsi = remaining row count
     */
    movq    %rdi, %r12
    movq    %rsi, %r13
    movq    %rdx, %r14
    movq    %rcx, %r15
    movq    %r8, %rbx
    movq    16(%rbp), %r10       /* B */
    movq    24(%rbp), %r11       /* C */

    vbroadcastsd %xmm0, %ymm15   /* alpha, scalar copy in xmm15 */
    vbroadcastsd %xmm1, %ymm14   /* beta,  scalar copy in xmm14 */

    /* tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]. */
    movq    %r12, %rsi

.Lmm2_tmp_row:
    xorl    %ecx, %ecx           /* j */

.Lmm2_tmp_vector_test:
    leaq    4(%rcx), %rax
    cmpq    %r13, %rax
    jg      .Lmm2_tmp_scalar_test

    vxorpd  %ymm5, %ymm5, %ymm5  /* four dot-product accumulators */
    leaq    (%r10,%rcx,8), %rax  /* &B[0][j] */
    movq    %r13, %rdi
    shlq    $3, %rdi             /* B row stride in bytes */
    xorl    %edx, %edx           /* k */

.Lmm2_tmp_vector_k:
    vbroadcastsd (%r9,%rdx,8), %ymm4
    vmovupd (%rax), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    addq    %rdi, %rax
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .Lmm2_tmp_vector_k

    vmulpd  %ymm15, %ymm5, %ymm5
    vmovupd %ymm5, (%r8,%rcx,8)
    addq    $4, %rcx
    jmp     .Lmm2_tmp_vector_test

.Lmm2_tmp_scalar_test:
    cmpq    %r13, %rcx
    jge     .Lmm2_tmp_row_done

.Lmm2_tmp_scalar:
    vxorpd  %xmm5, %xmm5, %xmm5
    leaq    (%r10,%rcx,8), %rax  /* &B[0][j] */
    movq    %r13, %rdi
    shlq    $3, %rdi
    xorl    %edx, %edx

.Lmm2_tmp_scalar_k:
    vmovsd  (%r9,%rdx,8), %xmm4
    vmulsd  (%rax), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    addq    %rdi, %rax
    incq    %rdx
    cmpq    %r14, %rdx
    jl      .Lmm2_tmp_scalar_k

    vmulsd  %xmm15, %xmm5, %xmm5
    vmovsd  %xmm5, (%r8,%rcx,8)
    incq    %rcx
    cmpq    %r13, %rcx
    jl      .Lmm2_tmp_scalar

.Lmm2_tmp_row_done:
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %r9            /* next A row */

    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %r8            /* next tmp row */

    decq    %rsi
    jnz     .Lmm2_tmp_row

    /* D[i][j] = beta * D[i][j] + sum_k tmp[i][k] * C[k][j]. */
    movq    %rbx, %r8            /* first tmp row */
    movq    32(%rbp), %r9        /* first D row */
    movq    %r12, %rsi

.Lmm2_d_row:
    xorl    %ecx, %ecx           /* j */

.Lmm2_d_vector_test:
    leaq    4(%rcx), %rax
    cmpq    %r15, %rax
    jg      .Lmm2_d_scalar_test

    vxorpd  %ymm5, %ymm5, %ymm5
    leaq    (%r11,%rcx,8), %rax  /* &C[0][j] */
    movq    %r15, %rdi
    shlq    $3, %rdi             /* C row stride in bytes */
    xorl    %edx, %edx           /* k */

.Lmm2_d_vector_k:
    vbroadcastsd (%r8,%rdx,8), %ymm4
    vmovupd (%rax), %ymm6
    vmulpd  %ymm4, %ymm6, %ymm6
    vaddpd  %ymm6, %ymm5, %ymm5
    addq    %rdi, %rax
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .Lmm2_d_vector_k

    vmovupd (%r9,%rcx,8), %ymm6
    vmulpd  %ymm14, %ymm6, %ymm6
    vaddpd  %ymm5, %ymm6, %ymm6
    vmovupd %ymm6, (%r9,%rcx,8)
    addq    $4, %rcx
    jmp     .Lmm2_d_vector_test

.Lmm2_d_scalar_test:
    cmpq    %r15, %rcx
    jge     .Lmm2_d_row_done

.Lmm2_d_scalar:
    vxorpd  %xmm5, %xmm5, %xmm5
    leaq    (%r11,%rcx,8), %rax  /* &C[0][j] */
    movq    %r15, %rdi
    shlq    $3, %rdi
    xorl    %edx, %edx

.Lmm2_d_scalar_k:
    vmovsd  (%r8,%rdx,8), %xmm4
    vmulsd  (%rax), %xmm4, %xmm6
    vaddsd  %xmm6, %xmm5, %xmm5
    addq    %rdi, %rax
    incq    %rdx
    cmpq    %r13, %rdx
    jl      .Lmm2_d_scalar_k

    vmulsd  (%r9,%rcx,8), %xmm14, %xmm6
    vaddsd  %xmm5, %xmm6, %xmm6
    vmovsd  %xmm6, (%r9,%rcx,8)
    incq    %rcx
    cmpq    %r15, %rcx
    jl      .Lmm2_d_scalar

.Lmm2_d_row_done:
    movq    %r13, %rax
    shlq    $3, %rax
    addq    %rax, %r8            /* next tmp row */

    movq    %r15, %rax
    shlq    $3, %rax
    addq    %rax, %r9            /* next D row */

    decq    %rsi
    jnz     .Lmm2_d_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size   mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
