/* call-id: 402174 */
/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * SysV: m = rdi, n = rsi, alpha = xmm0, A = rcx, B = r8
 *
 * B[i][j] <- alpha * (B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j])
 *
 * A is m x m unit lower triangular (only strictly sub-diagonal entries
 * used), B is m x n, both row-major. Rows of B are processed in
 * increasing order; rows k > i still hold their original values when
 * row i is computed.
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

    movq    %rdi, %r13                  /* r13 = m                        */
    movq    %rsi, %r14                  /* r14 = n (temporarily)          */
    movq    %rcx, %r15                  /* r15 = A                        */
    movq    %r8, %rbx                   /* rbx = B                        */

    movq    %r13, %r8
    salq    $3, %r8                     /* r8 = 8*m (row stride of A)     */
    movq    %r14, %r9
    salq    $3, %r9                     /* r9 = 8*n (row stride of B)     */

    movq    %r14, %rsi
    shrq    $2, %rsi                    /* rsi = n / 4 (full chunks)      */
    movq    %r14, %rdi
    andq    $3, %rdi                    /* rdi = n % 4 (tail columns)     */

    vbroadcastsd %xmm0, %ymm7           /* ymm7 = alpha broadcast         */

    xorl    %r12d, %r12d                /* i = 0 */
.Lrow_loop:
    movq    %r12, %rax
    imulq   %r9, %rax
    addq    %rbx, %rax                  /* rax = &B[i][0]                 */

    movq    %r13, %rbp
    subq    %r12, %rbp
    decq    %rbp                        /* rbp = m - 1 - i (k trip count) */

    /* ------ vectorized part: chunks of 4 columns ------ */
    movq    %rsi, %r11
    testq   %r11, %r11
    jz      .Ltail_start
    movq    %rax, %rdx                  /* rdx = &B[i][j], j = 0          */
.Lchunk_loop:
    vmovupd (%rdx), %ymm2               /* acc = B[i][j..j+3]             */
    movq    %rbp, %rcx
    testq   %rcx, %rcx
    jz      .Lk_done

    /* reset A column pointer: r10 = &A[i+1][i] = A + (i+1)*8m + 8*i */
    movq    %r15, %r10
    leaq    (%r10,%r12,8), %r10
    leaq    (%r10,%r8), %r10

    /* reset B row pointer: r14 = &B[i+1][j] */
    leaq    (%rdx,%r9), %r14
.Lk_loop:
    vbroadcastsd (%r10), %ymm3          /* a = A[k][i] in all lanes       */
    vmulpd  (%r14), %ymm3, %ymm3        /* a * B[k][j..j+3]               */
    vaddpd  %ymm3, %ymm2, %ymm2         /* acc += a * B[k][j..j+3]        */
    addq    %r8, %r10                   /* next A row                     */
    addq    %r9, %r14                   /* next B row                     */
    decq    %rcx
    jnz     .Lk_loop
.Lk_done:
    vmulpd  %ymm7, %ymm2, %ymm2         /* acc *= alpha                   */
    vmovupd %ymm2, (%rdx)
    addq    $32, %rdx
    decq    %r11
    jnz     .Lchunk_loop

    /* ------ scalar tail: leftover < 4 columns ------ */
.Ltail_start:
    movq    %rdi, %r11
    testq   %r11, %r11
    jz      .Lnext_row
    movq    %rsi, %rdx
    shlq    $5, %rdx
    addq    %rax, %rdx                  /* rdx = &B[i][4*(n/4)]           */
.Ltail_loop:
    vmovsd  (%rdx), %xmm1               /* acc = B[i][j]                  */
    movq    %rbp, %rcx
    testq   %rcx, %rcx
    jz      .Lsk_done

    /* reset A column pointer: r10 = &A[i+1][i] */
    movq    %r15, %r10
    leaq    (%r10,%r12,8), %r10
    leaq    (%r10,%r8), %r10

    /* reset B row pointer: r14 = &B[i+1][j] */
    leaq    (%rdx,%r9), %r14
.Lsk_loop:
    vmovsd  (%r10), %xmm3               /* A[k][i]                        */
    vmulsd  (%r14), %xmm3, %xmm3        /* A[k][i] * B[k][j]              */
    vaddsd  %xmm3, %xmm1, %xmm1         /* acc += ...                     */
    addq    %r8, %r10
    addq    %r9, %r14
    decq    %rcx
    jnz     .Lsk_loop
.Lsk_done:
    vmulsd  %xmm0, %xmm1, %xmm1         /* acc *= alpha                   */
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
