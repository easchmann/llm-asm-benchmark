/* call-id: 607963 */
/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
 *
 * A is m x m unit lower triangular (only strictly sub-diagonal entries
 * used), B is m x n, both row-major. Rows of B are processed in
 * increasing order (rows below the current one already hold their
 * final values, exactly as in the reference loop).
 */

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Save arguments: r13 = m, r15 = A, rbx = B (rsi = n kept in r14) */
    movq    %rdi, %r13                  /* r13 = m                        */
    movq    %rdx, %r15                  /* r15 = A                        */
    movq    %rcx, %rbx                  /* rbx = B                        */
    movq    %rsi, %r14                  /* r14 = n (temporarily)          */

    /* Byte strides: r8 = 8*m (A row stride), r9 = 8*n (B row stride) */
    movq    %r13, %r8
    salq    $3, %r8                     /* r8 = 8*m                       */
    movq    %r14, %r9
    salq    $3, %r9                     /* r9 = 8*n                       */

    /* Column decomposition: rsi = number of full 4-double chunks,
       rdi = number of leftover (tail) columns */
    movq    %r14, %rsi
    shrq    $2, %rsi
    movq    %r14, %rdi
    andq    $3, %rdi

    /* ymm7 = alpha broadcast to all lanes (alpha stays in xmm0 too) */
    vbroadcastsd %xmm0, %ymm7

    xorl    %r12d, %r12d                /* i = 0 */
.Lrow_loop:
    /* rax = base address of B row i */
    movq    %r12, %rax
    imulq   %r9, %rax
    addq    %rbx, %rax

    /* rbp = k trip count = m - 1 - i */
    movq    %r13, %rbp
    subq    %r12, %rbp
    decq    %rbp

    /* ---------------- vectorized part: chunks of 4 columns -------- */
    movq    %rsi, %r11
    testq   %r11, %r11
    jz      .Ltail_start
    movq    %rax, %rdx                  /* rdx = &B[i][j], j = 0 */
.Lchunk_loop:
    vmovupd (%rdx), %ymm2               /* acc = B[i][j..j+3]           */
    movq    %rbp, %rcx
    testq   %rcx, %rcx
    jz      .Lk_done
    leaq    (%r15,%r12,8), %r10
    addq    %r8, %r10                   /* r10 = &A[i+1][i]             */
    leaq    (%rdx,%r9), %r14            /* r14 = &B[i+1][j]             */
.Lk_loop:
    vbroadcastsd (%r10), %ymm3          /* a = A[k][i] in all lanes     */
    vmulpd  (%r14), %ymm3, %ymm3        /* a * B[k][j..j+3]             */
    vaddpd  %ymm3, %ymm2, %ymm2         /* acc += a * B[k][..]          */
    addq    %r8, %r10                   /* next A row                   */
    addq    %r9, %r14                   /* next B row                   */
    decq    %rcx
    jnz     .Lk_loop
.Lk_done:
    vmulpd  %ymm7, %ymm2, %ymm2         /* acc *= alpha                 */
    vmovupd %ymm2, (%rdx)
    addq    $32, %rdx
    decq    %r11
    jnz     .Lchunk_loop

    /* ---------------- scalar tail: leftover < 4 columns ----------- */
.Ltail_start:
    movq    %rdi, %r11
    testq   %r11, %r11
    jz      .Lnext_row
    movq    %rsi, %rdx
    shlq    $5, %rdx
    addq    %rax, %rdx                  /* rdx = &B[i][4*(n/4)]         */
.Ltail_loop:
    vmovsd  (%rdx), %xmm1               /* acc = B[i][j]                */
    movq    %rbp, %rcx
    testq   %rcx, %rcx
    jz      .Lsk_done
    leaq    (%r15,%r12,8), %r10
    addq    %r8, %r10                   /* r10 = &A[i+1][i]             */
    leaq    (%rdx,%r9), %r14            /* r14 = &B[i+1][j]             */
.Lsk_loop:
    vmovsd  (%r10), %xmm3               /* A[k][i]                      */
    vmulsd  (%r14), %xmm3, %xmm3        /* A[k][i] * B[k][j]            */
    vaddsd  %xmm3, %xmm1, %xmm1         /* acc += ...                   */
    addq    %r8, %r10
    addq    %r9, %r14
    decq    %rcx
    jnz     .Lsk_loop
.Lsk_done:
    vmulsd  %xmm0, %xmm1, %xmm1         /* acc *= alpha                 */
    vmovsd  %xmm1, (%rdx)
    addq    $8, %rdx
    decq    %r11
    jnz     .Ltail_loop

.Lnext_row:
    incq    %r12                        /* i++ */
    cmpq    %r13, %r12
    jb      .Lrow_loop

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
.Lend_trmm:
    .size   trmm, .-trmm

    .section .note.GNU-stack,"",@progbits
