/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * A : m x m, row-major, unit lower triangular (diag = 1, only A[k][i], k>i is used)
 * B : m x n, row-major, in/out
 *
 * for i = 0..m-1
 *   for j = 0..n-1
 *     acc = B[i][j]
 *     for k = i+1..m-1 : acc += A[k][i] * B[k][j]
 *     B[i][j] = alpha * acc
 *
 * AVX2 (4 doubles per chunk) for the main path, scalar SSE2 for n % 4 tail.
 * Multiplication is always done as separate mul + add (never FMA) to reproduce
 * the C rounding sequence exactly.
 */

        .text
        .p2align 4,,15
        .globl  trmm
        .type   trmm, @function
trmm:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    %rdi, %rbx              /* rbx = m                        */
        movq    %rsi, %rbp              /* rbp = n                        */
        movq    %rcx, %r15              /* r15 = &B[i*n]  (row i of B)    */
        leaq    (,%rdi,8), %r13         /* r13 = 8*m = A row stride       */
        leaq    (,%rsi,8), %r12         /* r12 = 8*n = B row stride       */
        leaq    (%rdx, %r13), %r14      /* r14 = &A[(i+1)*m + i], i = 0   */
        vbroadcastsd %xmm0, %ymm14      /* alpha in all 4 lanes           */
        xorl    %edi, %edi              /* i = 0                          */

.Liloop:
        cmpq    %rbx, %rdi
        jge     .Ldone

        /* kcount = m - i - 1  (number of k iterations) */
        movq    %rbx, %rsi
        subq    %rdi, %rsi
        decq    %rsi

        /* ---------------- vector path: n4 = n >> 2 blocks of 4 columns --- */
        movq    %rbp, %r9
        shrq    $2, %r9                 /* r9 = n4                        */
        testq   %r9, %r9
        je      .Lvec_done
        movq    %r15, %r8               /* r8 = pB = &B[i*n + j]          */

.Lvec:
        vmovupd (%r8), %ymm0            /* acc = B[i, j..j+3]             */
        movq    %r14, %rax              /* rax = &A[k*m + i], k = i+1     */
        leaq    (%r8, %r12), %rcx       /* rcx = &B[k*n + j], k = i+1     */
        movq    %rsi, %r10              /* r10 = kcount                   */
        testq   %r10, %r10
        je      .Lkvec_done

.Lkvec:
        vbroadcastsd (%rax), %ymm1      /* A[k][i] -> 4 lanes             */
        vmovupd (%rcx), %ymm2           /* B[k, j..j+3]                   */
        vmulpd  %ymm2, %ymm1, %ymm1     /* prod = A * B  (rounded here)   */
        vaddpd  %ymm1, %ymm0, %ymm0     /* acc += prod   (rounded here)   */
        addq    %r13, %rax              /* next A row                     */
        addq    %r12, %rcx              /* next B row                     */
        decq    %r10
        jne     .Lkvec

.Lkvec_done:
        vmulpd  %ymm14, %ymm0, %ymm0    /* acc *= alpha                   */
        vmovupd %ymm0, (%r8)            /* store B[i, j..j+3]             */
        addq    $32, %r8
        decq    %r9
        jne     .Lvec

.Lvec_done:
        /* ---------------- scalar tail: n & 3 remaining columns ---------- */
        movq    %rbp, %r10
        andq    $3, %r10                /* r10 = ntail                    */
        testq   %r10, %r10
        je      .Ltail_done
        leaq    (,%r10,8), %r8          /* 8 * ntail                      */
        movq    %r12, %r9               /* 8*n - 8*ntail                  */
        subq    %r8, %r9
        leaq    (%r15, %r9), %r8        /* r8 = &B[i*n + j] first column  */

.Ltail:
        vmovsd  (%r8), %xmm3            /* s = B[i][j]                    */
        movq    %r14, %rax              /* rax = &A[(i+1)*m + i]          */
        leaq    (%r8, %r12), %rcx       /* rcx = &B[(i+1)*n + j]          */
        movq    %rsi, %r11              /* r11 = kcount                   */
        testq   %r11, %r11
        je      .Lktail_done

.Lktail:
        vmovsd  (%rax), %xmm1
        vmulsd  (%rcx), %xmm1, %xmm1    /* A[k][i] * B[k][j]              */
        vaddsd  %xmm1, %xmm3, %xmm3     /* s += ...                       */
        addq    %r13, %rax
        addq    %r12, %rcx
        decq    %r11
        jne     .Lktail

.Lktail_done:
        vmulsd  %xmm0, %xmm3, %xmm3     /* s *= alpha (xmm0 = alpha)      */
        vmovsd  %xmm3, (%r8)
        addq    $8, %r8
        decq    %r10
        jne     .Ltail

.Ltail_done:
        /* next i: advance B row, A column pointer, and counter            */
        addq    %r12, %r15              /* next B row                     */
        addq    %r13, %r14              /* next A row step                */
        addq    $8, %r14                /* next A column                  */
        incq    %rdi
        jmp     .Liloop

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

        .section .note.GNU-stack,"",@progbits
