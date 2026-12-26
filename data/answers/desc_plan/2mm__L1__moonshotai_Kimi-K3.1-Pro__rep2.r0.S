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

    /* Preserve the dimensions and the original tmp base. */
    movq    %rdi, %r12              /* ni */
    movq    %rsi, %r13              /* nj */
    movq    %rdx, %r14              /* nk */
    movq    %rcx, %r15              /* nl */
    movq    %r8, %rbx               /* original tmp */

    vbroadcastsd %xmm0, %ymm14      /* alpha in all four lanes */
    vbroadcastsd %xmm1, %ymm15      /* beta in all four lanes */

    /*
     * Pass 1: tmp[i][j] = alpha * sum_k A[i][k] * B[k][j]
     *
     * r9  = current A row
     * r8  = B base
     * r11 = current tmp row
     * r10 = 8*nj
     * rdi = remaining rows
     */
    movq    16(%rbp), %r8           /* B */
    movq    %rbx, %r11
    leaq    (,%r13,8), %r10
    movq    %r12, %rdi

.Lmm2_p1_row:
    xorl    %esi, %esi              /* j = 0 */

.Lmm2_p1_vector_test:
    movq    %r13, %rdx
    subq    %rsi, %rdx              /* nj - j */
    cmpq    $4, %rdx
    jl      .Lmm2_p1_tail_test

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r9, %rax               /* &A[i][0] */
    leaq    (%r8,%rsi,8), %rcx      /* &B[0][j] */
    movq    %r14, %rdx              /* k = nk */

.Lmm2_p1_vector_k:
    vbroadcastsd (%rax), %ymm2
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %rax
    addq    %r10, %rcx
    decq    %rdx
    jnz     .Lmm2_p1_vector_k

    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rsi,8)
    addq    $4, %rsi
    jmp     .Lmm2_p1_vector_test

.Lmm2_p1_tail_test:
    cmpq    %r13, %rsi
    jge     .Lmm2_p1_row_done

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r9, %rax               /* &A[i][0] */
    leaq    (%r8,%rsi,8), %rcx      /* &B[0][j] */
    movq    %r14, %rdx              /* k = nk */

.Lmm2_p1_scalar_k:
    vmovsd  (%rax), %xmm2
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    addq    %r10, %rcx
    decq    %rdx
    jnz     .Lmm2_p1_scalar_k

    vmulsd  %xmm14, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rsi,8)
    incq    %rsi
    jmp     .Lmm2_p1_tail_test

.Lmm2_p1_row_done:
    leaq    (%r9,%r14,8), %r9       /* next A row: 8*nk bytes */
    addq    %r10, %r11              /* next tmp row */
    decq    %rdi
    jnz     .Lmm2_p1_row

    /*
     * Pass 2: D[i][j] = beta*D[i][j] + sum_k tmp[i][k]*C[k][j]
     *
     * r9  = current D row
     * r8  = C base
     * r11 = current tmp row
     * r10 = 8*nl
     * rdi = remaining rows
     */
    movq    24(%rbp), %r8           /* C */
    movq    32(%rbp), %r9           /* D */
    movq    %rbx, %r11
    leaq    (,%r15,8), %r10
    movq    %r12, %rdi

.Lmm2_p2_row:
    xorl    %esi, %esi              /* j = 0 */

.Lmm2_p2_vector_test:
    movq    %r15, %rdx
    subq    %rsi, %rdx              /* nl - j */
    cmpq    $4, %rdx
    jl      .Lmm2_p2_tail_test

    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r11, %rax              /* &tmp[i][0] */
    leaq    (%r8,%rsi,8), %rcx      /* &C[0][j] */
    movq    %r13, %rdx              /* k = nj */

.Lmm2_p2_vector_k:
    vbroadcastsd (%rax), %ymm2
    vmovupd (%rcx), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $8, %rax
    addq    %r10, %rcx
    decq    %rdx
    jnz     .Lmm2_p2_vector_k

    vmovupd (%r9,%rsi,8), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rsi,8)
    addq    $4, %rsi
    jmp     .Lmm2_p2_vector_test

.Lmm2_p2_tail_test:
    cmpq    %r15, %rsi
    jge     .Lmm2_p2_row_done

    vxorpd  %xmm0, %xmm0, %xmm0
    movq    %r11, %rax              /* &tmp[i][0] */
    leaq    (%r8,%rsi,8), %rcx      /* &C[0][j] */
    movq    %r13, %rdx              /* k = nj */

.Lmm2_p2_scalar_k:
    vmovsd  (%rax), %xmm2
    vmovsd  (%rcx), %xmm1
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rax
    addq    %r10, %rcx
    decq    %rdx
    jnz     .Lmm2_p2_scalar_k

    vmovsd  (%r9,%rsi,8), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rsi,8)
    incq    %rsi
    jmp     .Lmm2_p2_tail_test

.Lmm2_p2_row_done:
    leaq    (%r11,%r13,8), %r11     /* next tmp row: 8*nj bytes */
    addq    %r10, %r9               /* next D row */
    decq    %rdi
    jnz     .Lmm2_p2_row

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size mm2, .-mm2
.section .note.GNU-stack,"",@progbits
