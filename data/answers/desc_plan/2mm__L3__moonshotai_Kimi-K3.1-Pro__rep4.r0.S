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
    subq    $48, %rsp

    /* Preserve the dimensions and the original tmp base. */
    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* nl */
    movq    %r8, %rbx               /* tmp base */

    vbroadcastsd %xmm0, %ymm14      /* alpha */
    vbroadcastsd %xmm1, %ymm15      /* beta */

    /*
     * Local storage:
     * -48(%rbp): 8*nk                 (A row stride)
     * -56(%rbp): 8*nj                 (B/tmp row stride)
     * -64(%rbp): 8*nl                 (C/D row stride)
     * -72(%rbp): 8*(nj & ~3)          (pass 1 vector limit)
     * -80(%rbp): 8*(nl & ~3)          (pass 2 vector limit)
     */
    movq    %r14, %rax
    shlq    $3, %rax
    movq    %rax, -48(%rbp)

    movq    %r13, %rsi
    shlq    $3, %rsi
    movq    %rsi, -56(%rbp)

    movq    %r15, %rax
    shlq    $3, %rax
    movq    %rax, -64(%rbp)

    movq    %r13, %rax
    andq    $-4, %rax
    shlq    $3, %rax
    movq    %rax, -72(%rbp)

    movq    %r15, %rax
    andq    $-4, %rax
    shlq    $3, %rax
    movq    %rax, -80(%rbp)

    /* Pass 1: tmp[i,j] = alpha * sum_k A[i,k] * B[k,j]. */
    movq    16(%rbp), %r8           /* B base */
    movq    %rbx, %r10              /* current tmp row */
    movq    %r12, %r11              /* rows remaining */
    movq    -56(%rbp), %rsi         /* B row stride */
                                    /* r9 still holds A */

.Lp1_row:
    xorl    %edi, %edi              /* current column byte offset */

.Lp1_vector_test:
    cmpq    -72(%rbp), %rdi
    jge     .Lp1_scalar_test

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r9, %rax               /* &A[i,0] */
    movq    %r8, %rdx
    addq    %rdi, %rdx              /* &B[0,j] */
    movq    %r14, %rcx              /* nk */

.Lp1_vector_k:
    vbroadcastsd (%rax), %ymm2
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %rax
    addq    %rsi, %rdx
    decq    %rcx
    jnz     .Lp1_vector_k

    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rdi)
    addq    $32, %rdi
    jmp     .Lp1_vector_test

.Lp1_scalar_test:
    cmpq    %rsi, %rdi
    jge     .Lp1_row_done

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r9, %rax               /* &A[i,0] */
    movq    %r8, %rdx
    addq    %rdi, %rdx              /* &B[0,j] */
    movq    %r14, %rcx              /* nk */

.Lp1_scalar_k:
    vmovsd  (%rax), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    addq    %rsi, %rdx
    decq    %rcx
    jnz     .Lp1_scalar_k

    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r10,%rdi)
    addq    $8, %rdi
    jmp     .Lp1_scalar_test

.Lp1_row_done:
    addq    -48(%rbp), %r9          /* next A row */
    addq    %rsi, %r10              /* next tmp row */
    decq    %r11
    jnz     .Lp1_row

    /*
     * Pass 2:
     * D[i,j] = beta * D_old[i,j] + sum_k tmp[i,k] * C[k,j].
     */
    movq    24(%rbp), %r8           /* C base */
    movq    %rbx, %r9               /* current tmp row */
    movq    32(%rbp), %r10          /* current D row */
    movq    %r12, %r11              /* rows remaining */
    movq    -64(%rbp), %rsi         /* C/D row stride */

.Lp2_row:
    xorl    %edi, %edi

.Lp2_vector_test:
    cmpq    -80(%rbp), %rdi
    jge     .Lp2_scalar_test

    vmovupd (%r10,%rdi), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm0    /* beta * old D */
    movq    %r9, %rax               /* &tmp[i,0] */
    movq    %r8, %rdx
    addq    %rdi, %rdx              /* &C[0,j] */
    movq    %r13, %rcx              /* nj */

.Lp2_vector_k:
    vbroadcastsd (%rax), %ymm2
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %rax
    addq    %rsi, %rdx
    decq    %rcx
    jnz     .Lp2_vector_k

    vmovupd %ymm0, (%r10,%rdi)
    addq    $32, %rdi
    jmp     .Lp2_vector_test

.Lp2_scalar_test:
    cmpq    %rsi, %rdi
    jge     .Lp2_row_done

    vmovsd  (%r10,%rdi), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0    /* beta * old D */
    movq    %r9, %rax               /* &tmp[i,0] */
    movq    %r8, %rdx
    addq    %rdi, %rdx              /* &C[0,j] */
    movq    %r13, %rcx              /* nj */

.Lp2_scalar_k:
    vmovsd  (%rax), %xmm2
    vmulsd  (%rdx), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $8, %rax
    addq    %rsi, %rdx
    decq    %rcx
    jnz     .Lp2_scalar_k

    vmovsd  %xmm0, (%r10,%rdi)
    addq    $8, %rdi
    jmp     .Lp2_scalar_test

.Lp2_row_done:
    addq    -56(%rbp), %r9          /* next tmp row */
    addq    %rsi, %r10              /* next D row */
    decq    %r11
    jnz     .Lp2_row

    vzeroupper
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
