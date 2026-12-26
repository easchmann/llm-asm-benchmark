/*
 * void trmm(long m, long n, double alpha, const double *A, double *B);
 *
 *   B := alpha * A^T * B
 *
 * A : m x m unit lower triangular, row major (row length m)
 *       A[k][i] = 0   for k < i   (above diagonal, ignored)
 *       A[k][i] = 1   for k == i  (implicit diagonal)
 *       A[k][i] = ... for k > i   (below diagonal, used)
 * B : m x n, row major (row length n), read and overwritten in place.
 *
 *   C[i][j] = alpha * sum_k A[k][i] * B[k][j]
 *           = alpha * ( B[i][j] + sum_{k=i+1}^{m-1} A[k][i] * B[k][j] )
 *
 * The rows of B are computed from the top down: row i only reads rows k > i
 * of the incoming B, and those rows have not been touched yet, so the update
 * is safely done in place.
 *
 * The column loop (j) is vectorised over 8 and then 4 doubles, with the
 * product-sum over k kept in ymm registers; the n % 4 remaining columns are
 * done with scalar SSE.
 *
 * x86-64 System V:  rdi = m, rsi = n, xmm0 = alpha, rdx = A, rcx = B
 *
 * Register use inside the loops:
 *   r12 = m            r13 = n
 *   r14 = 8*m          r15 = 8*n        (A column step, B row step)
 *   r10 = rows left    r11 = k count = m-1-i
 *   rbx = &A[i+1][i]   rbp = &B[i][0]
 *   ymm15 = alpha broadcast to 4 lanes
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

        /* ymm15 = [alpha alpha alpha alpha] */
        vmovddup    %xmm0, %xmm14
        vinsertf128 $1, %xmm14, %ymm14, %ymm15

        movq    %rdi, %r12              /* m                       */
        movq    %rsi, %r13              /* n                       */
        movq    %rdx, %rbx              /* A                       */
        movq    %rcx, %rbp              /* B                       */
        leaq    (,%rdi,8), %r14         /* 8*m : step down a column of A */
        leaq    (,%rsi,8), %r15         /* 8*n : step down a row of B    */

        testq   %r12, %r12
        jle     .Lret
        testq   %r13, %r13
        jle     .Lret

        addq    %r14, %rbx              /* rbx = &A[1][0]          */
        movq    %r12, %r10              /* rows remaining          */
        movq    %r12, %r11
        decq    %r11                    /* r11 = m-1-i : k terms   */

        .p2align 4
.Lrow:
        xorl    %ecx, %ecx              /* byte offset inside the current row */

        /* ---------- 8 columns per iteration ---------- */
        movq    %r13, %rdi
        shrq    $3, %rdi
        je      .Lb4
        .p2align 4
.Lb8:
        vmovupd (%rbp,%rcx),   %ymm0
        vmovupd 32(%rbp,%rcx), %ymm3
        movq    %r11, %rax
        leaq    (%rbp,%r15), %r9        /* B[k][*], k = i+1        */
        testq   %rax, %rax
        je      .Lnok8
        movq    %rbx, %r8               /* &A[k][i]                */
        .p2align 4
.Lk8:
        vbroadcastsd (%r8), %ymm1
        vmovupd (%r9),     %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        vmovupd 32(%r9),   %ymm4
        vmulpd  %ymm1, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        addq    %r14, %r8
        addq    %r15, %r9
        decq    %rax
        jnz     .Lk8
.Lnok8:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rbp,%rcx)
        vmulpd  %ymm15, %ymm3, %ymm3
        vmovupd %ymm3, 32(%rbp,%rcx)
        addq    $64, %rcx
        decq    %rdi
        jnz     .Lb8

        /* ---------- 4 columns, only if (n & 4) ---------- */
.Lb4:
        testq   $4, %r13
        je      .Ltail
        vmovupd (%rbp,%rcx), %ymm0
        movq    %r11, %rax
        testq   %rax, %rax
        je      .Lnok4
        movq    %rbx, %r8
        leaq    (%rbp,%r15), %r9
        .p2align 4
.Lk4:
        vbroadcastsd (%r8), %ymm1
        vmovupd (%r9), %ymm2
        vmulpd  %ymm1, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0
        addq    %r14, %r8
        addq    %r15, %r9
        decq    %rax
        jnz     .Lk4
.Lnok4:
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%rbp,%rcx)
        addq    $32, %rcx

        /* ---------- n % 4 columns, scalar ---------- */
.Ltail:
        movq    %r13, %rdx
        andq    $3, %rdx
        je      .Lnext
        .p2align 4
.Lts:
        vmovsd  (%rbp,%rcx), %xmm0
        movq    %r11, %rax
        testq   %rax, %rax
        je      .Lnok1
        movq    %rbx, %r8
        leaq    (%rbp,%r15), %r9
.Lk1:
        vmovsd  (%r8), %xmm1
        vmulsd  (%r9,%rcx), %xmm1, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0
        addq    %r14, %r8
        addq    %r15, %r9
        decq    %rax
        jnz     .Lk1
.Lnok1:
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%rbp,%rcx)
        addq    $8, %rcx
        decq    %rdx
        jnz     .Lts

        /* ---------- next output row ---------- */
.Lnext:
        addq    %r15, %rbp              /* &B[i+1][0]              */
        addq    %r14, %rbx              /* next column of A:        */
        addq    $8,   %rbx              /*   + 8*(m+1) in total     */
        decq    %r11
        decq    %r10
        jnz     .Lrow

.Lret:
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
