/* call-id: 779669 */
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
 *
 * Register map:
 *   r12 = i (row index)      r13 = m            r15 = A
 *   rbx = B                  r8  = 8*m (A stride) r9 = 8*n (B stride)
 *   rdi = n/4 (chunk count)  rsi = n%4 (tail count)
 *   rbp = k trip count (m-1-i) for current row
 *   rax = &B[i][0],  rdx = &B[i][j],  r10/r14 = transient pointers
 *   ymm7 = alpha broadcast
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
    movq    %rcx, %r15                  /* r15 = A                        */
    movq    %r8,  %rbx                  /* rbx = B                        */

    movq    %r13, %r8
    salq    $3, %r8                     /* r8 = 8*m (row stride of A)     */
    movq    %rsi, %r9
    salq    $3, %r9                     /* r9 = 8*n (row stride of B)     */

    movq    %rsi, %rdi
    shrq    $2, %rdi                    /* rdi = n / 4 (full chunks)      */
    andq    $3, %rsi                    /* rsi = n % 4 (tail columns)     */

    vbroadcastsd %xmm0, %ymm7           /* ymm7 = alpha broadcast         */

    xorl    %r12d, %r12d                /* i = 0 */
.Lrow_loop:
    /* rax = &B[i][0] = B + i * 8n */
    movq    %r12, %rax
    imulq   %r9, %rax
    addq    %rbx, %rax

    /* rbp = k trip count = m - 1 - i */
    movq    %r13, %rbp
    subq    %r12, %rbp
    decq    %rbp

    /* ---------------- vector part: chunks of 4 columns ---------------- */
    movq    %rdi, %r11
    testq   %r11, %r11
    jz      .Ltail_start
    movq    %rax, %rdx                  /* rdx = &B[i][j], j = 0          */
.Lchunk_loop:
    vmovupd (%rdx), %ymm2               /* acc = B[i][j..j+3]             */
    movq    %rbp, %rcx                  /* k trip count                   */
    testq   %rcx, %rcx
    jz      .Lck_done

    /* r10 = &A[i+1][i] = A + (i+1)*8m + 8i */
    movq    %r12, %r10
    imulq   %r8, %r10                   /* i * 8m                         */
    leaq    (%r10,%r12,8), %r10         /* i * 8m + 8i  = &A[i][i]        */
    addq    %r15, %r10
    addq    %r8, %r10                   /* + 8m  = &A[i+1][i]             */

    /* r14 = &B[i+1][j] */
    leaq    (%rdx,%r9), %r14
.Lk_loop:
    vbroadcastsd (%r10), %ymm3          /* a = A[k][i] in all lanes       */
    vmulpd  (%r14), %ymm3, %ymm3        /* a * B[k][j..j+3]               */
    vaddpd  %ymm3, %ymm2, %ymm2         /* acc += a * B[k][j..j+3]        */
    addq    %r8, %r10                   /* next A row                     */
    addq    %r9, %r14                   /* next B row                     */
    decq    %rcx
    jnz     .Lk_loop
.Lck_done:
    vmulpd  %ymm7, %ymm2, %ymm2         /* acc *= alpha                   */
    vmovupd %ymm2, (%rdx)
    addq    $32, %rdx                   /* next chunk of 4 columns        */
    decq    %r11
    jnz     .Lchunk_loop

    /* ------------- scalar tail: leftover < 4 columns ------------------- */
.Ltail_start:
    movq    %rsi, %r11
    testq   %r11, %r11
    jz      .Lnext_row
    movq    %rdi, %rdx
    shlq    $5, %rdx                    /* 32 * (n/4) bytes               */
    addq    %rax, %rdx                  /* rdx = &B[i][4*(n/4)]           */
.Ltail_loop:
    vmovsd  (%rdx), %xmm1               /* acc = B[i][j]                  */
    movq    %rbp, %rcx                  /* k trip count                   */
    testq   %rcx, %rcx
    jz      .Lsk_done

    /* r10 = &A[i+1][i] = A + (i+1)*8m + 8i */
    movq    %r12, %r10
    imulq   %r8, %r10                   /* i * 8m                         */
    leaq    (%r10,%r12,8), %r10         /* i * 8m + 8i  = &A[i][i]        */
    addq    %r15, %r10
    addq    %r8, %r10                   /* + 8m  = &A[i+1][i]             */

    /* r14 = &B[i+1][j] */
    leaq    (%rdx,%r9), %r14
.Lsk_loop:
    vbroadcastsd (%r10), %xmm3          /* A[k][i]                        */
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
