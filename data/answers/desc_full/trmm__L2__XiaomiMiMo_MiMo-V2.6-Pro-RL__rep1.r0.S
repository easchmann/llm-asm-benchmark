/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 *   B := alpha * A^T * B      (in place)
 *
 *   A : m x m unit lower triangular, row major.  Only the strictly lower
 *       entries A[k][i] (k > i) are referenced; the diagonal is taken to
 *       be 1 and everything above it is ignored.
 *   B : m x n, row major, overwritten with the result.
 *
 * System V AMD64:  rdi = m,  rsi = n,  xmm0 = alpha,  rdx = A,  rcx = B
 *
 * Row i of the result is
 *      alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] ).
 * Rows are produced in increasing i; the update of row i only reads rows
 * k >= i, so the writeback can be done in place.
 */

        .text
        .p2align 4
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %r15              /* r15 = m                     */
        movq    %rsi, %r14              /* r14 = n                     */
        movq    %rdx, %r12              /* r12 = A                     */
        movq    %rcx, %r13              /* r13 = B                     */

        movq    %rsi, %rbx
        shlq    $3, %rbx                /* rbx = 8*n  (row stride B)  */
        movq    %rdi, %rbp
        shlq    $3, %rbp                /* rbp = 8*m  (row stride A)  */

        vbroadcastsd %xmm0, %ymm15      /* ymm15 = alpha,alpha,alpha,alpha */

        testq   %r15, %r15
        jle     .Ldone
        testq   %r14, %r14
        jle     .Ldone

        movq    %r14, %r11
        andq    $-16, %r11              /* columns handled 16 at a time */

        movq    %r13, %rsi              /* rsi  = &B[i][0]             */
        leaq    (%r13,%rbx), %r9        /* r9   = &B[i+1][0]           */
        leaq    (%r12,%rbp), %r10       /* r10  = &A[i+1][i]  (i = 0)  */
        xorq    %rdi, %rdi              /* i = 0                       */

.Li:
        cmpq    %r15, %rdi
        jge     .Ldone

        xorq    %rax, %rax              /* j = 0                       */

        /* ---- 16 columns at a time --------------------------------- */
.Lj16:
        cmpq    %r11, %rax
        jge     .Ltail

        /* ymm0..ymm3 = B[i][j .. j+15]  (accumulator)              */
        vmovupd   (%rsi,%rax,8), %ymm0
        vmovupd  32(%rsi,%rax,8), %ymm1
        vmovupd  64(%rsi,%rax,8), %ymm2
        vmovupd  96(%rsi,%rax,8), %ymm3

        movq    %r10, %rdx              /* &A[k][i]                    */
        leaq    (%r9,%rax,8), %r8       /* &B[k][j]                    */
        movq    %r15, %rcx
        subq    %rdi, %rcx
        decq    %rcx                    /* rcx = m - i - 1             */
        testq   %rcx, %rcx
        jle     .Lstore16

.Lk16:
        vbroadcastsd (%rdx), %ymm4      /* ymm4 = A[k][i]              */
        vmovupd   (%r8),    %ymm8
        vmovupd  32(%r8),   %ymm9
        vmovupd  64(%r8),   %ymm10
        vmovupd  96(%r8),   %ymm11

        vmulpd   %ymm4, %ymm8,  %ymm8   /* ymmN = A[k][i] * B[k][j..] */
        vmulpd   %ymm4, %ymm9,  %ymm9
        vmulpd   %ymm4, %ymm10, %ymm10
        vmulpd   %ymm4, %ymm11, %ymm11

        vaddpd   %ymm8,  %ymm0, %ymm0   /* accumulate                 */
        vaddpd   %ymm9,  %ymm1, %ymm1
        vaddpd   %ymm10, %ymm2, %ymm2
        vaddpd   %ymm11, %ymm3, %ymm3

        addq    %rbp, %rdx              /* next row of A               */
        addq    %rbx, %r8               /* next row of B               */
        decq    %rcx
        jnz     .Lk16

.Lstore16:
        vmulpd   %ymm15, %ymm0, %ymm0   /* * alpha                     */
        vmulpd   %ymm15, %ymm1, %ymm1
        vmulpd   %ymm15, %ymm2, %ymm2
        vmulpd   %ymm15, %ymm3, %ymm3

        vmovupd  %ymm0,   (%rsi,%rax,8) /* write back B[i][j...]        */
        vmovupd  %ymm1,  32(%rsi,%rax,8)
        vmovupd  %ymm2,  64(%rsi,%rax,8)
        vmovupd  %ymm3,  96(%rsi,%rax,8)

        addq    $16, %rax
        cmpq    %r11, %rax
        jb      .Lj16

        /* ---- remaining 0..15 columns ----------------------------- */
.Ltail:
        cmpq    %r14, %rax
        jae     .Lnexti

.Ltj:
        vmovsd  (%rsi,%rax,8), %xmm1    /* acc = B[i][j]               */
        movq    %r10, %rdx              /* &A[i+1][i]                  */
        leaq    (%r9,%rax,8), %r8       /* &B[i+1][j]                  */
        movq    %r15, %rcx
        subq    %rdi, %rcx
        decq    %rcx                    /* m - i - 1                   */
        testq   %rcx, %rcx
        jle     .Ltj_store

.Ltk:
        vmovsd  (%rdx), %xmm2           /* A[k][i]                     */
        vmulsd  (%r8), %xmm2, %xmm2     /* A[k][i] * B[k][j]           */
        vaddsd  %xmm2, %xmm1, %xmm1
        addq    %rbp, %rdx
        addq    %rbx, %r8
        decq    %rcx
        jnz     .Ltk

.Ltj_store:
        vmulsd  %xmm15, %xmm1, %xmm1    /* * alpha                     */
        vmovsd  %xmm1, (%rsi,%rax,8)
        incq    %rax
        cmpq    %r14, %rax
        jb      .Ltj

        /* ---- next row i ----------------------------------------- */
.Lnexti:
        addq    %rbx, %rsi              /* &B[i+1][0]                  */
        addq    %rbx, %r9               /* &B[i+2][0]                  */
        addq    %rbp, %r10              /* &A[i+2][i+1]                */
        addq    $8,   %r10
        incq    %rdi
        jmp     .Li

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret

        .size   trmm, .-trmm
        .section        .note.GNU-stack,"",@progbits
