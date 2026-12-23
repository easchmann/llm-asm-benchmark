/*  void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 *  B <- alpha * A^T * B, in place.
 *  A is m x m unit lower triangular, row-major (only A[k][i], k > i, is used;
 *  the diagonal is implicitly 1).  B is m x n, row-major.
 *
 *  C[i][j] = alpha * ( B[i][j] + sum_{k=i+1..m-1} A[k][i] * B[k][j] )
 *
 *  Rows of B are processed for i = 0,1,...,m-1 in increasing order and each
 *  row is overwritten as soon as it is finished: row i needs only rows >= i,
 *  so rows k > i are still untouched when row i is computed.
 *
 *  System V AMD64 ABI (m=%rdi, n=%rsi, alpha=%xmm0, A=%rdx, B=%rcx),
 *  GNU assembler, AT&T syntax, no calls, AVX/SSE2 scalar work.
 */

        .text
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdx, %r12              /* r12 = A */
        movq    %rcx, %r13              /* r13 = B */
        leaq    (,%rsi,8), %rbx         /* rbx = 8*n : row stride of B */
        leaq    (,%rdi,8), %rbp         /* rbp = 8*m : row stride of A */
        movq    %rbx, %r8
        andq    $-32, %r8               /* r8  = 32*floor(n/4) : bytes of vector part */
        movq    %rdi, %rax
        imulq   %rbx, %rax              /* rax = 8*m*n */
        leaq    (%r13,%rax), %r11       /* r11 = one past the last element of B */

        /* ymm1 = alpha broadcast to all four double lanes */
        vmovddup %xmm0, %xmm1
        vinsertf128 $1, %xmm1, %ymm1, %ymm1

        leaq    (%r12,%rbp), %rdi       /* rdi = &A[i+1][i] for i = 0 */
        movq    %r13, %r14              /* r14 = &B[i][0] for i = 0 */

        .p2align 4
.Louter:
        leaq    (%r14,%rbx), %r9        /* r9  = &B[i+1][0] = row end */
        leaq    (%r14,%r8), %r10        /* r10 = end of the vector part of row i */

        /* ---- (a) unit-diagonal term: row i *= alpha ---- */
        movq    %r14, %rdx
        cmpq    %r10, %rdx
        je      .Lscale_tail
        .p2align 4
.Lscale_vec:
        vmovupd (%rdx), %ymm4
        vmulpd  %ymm1, %ymm4, %ymm4
        vmovupd %ymm4, (%rdx)
        addq    $32, %rdx
        cmpq    %r10, %rdx
        jne     .Lscale_vec
.Lscale_tail:
        cmpq    %r9, %rdx
        je      .Lscale_done
        .p2align 4
.Lscale_one:
        vmovsd  (%rdx), %xmm4
        vmulsd  %xmm0, %xmm4, %xmm4
        vmovsd  %xmm4, (%rdx)
        addq    $8, %rdx
        cmpq    %r9, %rdx
        jne     .Lscale_one
.Lscale_done:

        /* ---- (b) rows k = i+1 .. m-1: row i += (alpha*A[k][i]) * row k ---- */
        cmpq    %r11, %r9               /* last row of B: no k at all */
        je      .Lk_done
        movq    %r9, %rsi               /* rsi = pB_k = &B[i+1][0] */
        movq    %rdi, %r15              /* r15 = pA   = &A[i+1][i] */
        .p2align 4
.Lk:
        vbroadcastsd (%r15), %ymm2      /* ymm2 = A[k][i] in 4 lanes */
        vmulpd  %ymm1, %ymm2, %ymm2     /* ymm2 = alpha*A[k][i] in 4 lanes */
        vmovapd %xmm2, %xmm5            /* xmm5 = alpha*A[k][i] (scalar) */
        movq    %r14, %rdx              /* p = &B[i][0] */
        movq    %rsi, %rcx              /* q = &B[k][0] */
        cmpq    %r10, %rdx
        je      .Lupd_tail
        .p2align 4
.Lupd_vec:
        vmovupd (%rcx), %ymm3
        vmovupd (%rdx), %ymm4
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  %ymm4, %ymm3, %ymm4
        vmovupd %ymm4, (%rdx)
        addq    $32, %rdx
        addq    $32, %rcx
        cmpq    %r10, %rdx
        jne     .Lupd_vec
.Lupd_tail:
        cmpq    %r9, %rdx
        je      .Lupd_done
        .p2align 4
.Lupd_one:
        vmovsd  (%rcx), %xmm3
        vmulsd  %xmm5, %xmm3, %xmm3
        vaddsd  (%rdx), %xmm3, %xmm3
        vmovsd  %xmm3, (%rdx)
        addq    $8, %rdx
        addq    $8, %rcx
        cmpq    %r9, %rdx
        jne     .Lupd_one
.Lupd_done:
        addq    %rbx, %rsi              /* next row of B */
        addq    %rbp, %r15              /* next element of column i of A */
        cmpq    %r11, %rsi              /* up to the end of B */
        jne     .Lk
.Lk_done:
        addq    %rbx, %r14              /* next row i of B */
        leaq    8(%rbp,%rdi), %rdi      /* &A[i+2][i+1] = &A[i+1][i] + 8*m + 8 */
        cmpq    %r11, %r14
        jne     .Louter

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm

        .section .note.GNU-stack,"",@progbits
