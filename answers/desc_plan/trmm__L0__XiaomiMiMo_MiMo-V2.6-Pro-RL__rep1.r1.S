/*
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 *
 * A : m x m, row-major, unit lower triangular.
 *     Only A[k*m + i] with k > i is used (diag is implicitly 1, the rest
 *     of A holds garbage and is never read).
 * B : m x n, row-major, input/output.
 *
 * for (i = 0; i < m; i++)
 *   for (j = 0; j < n; j++) {
 *     for (k = i+1; k < m; k++)
 *       B[i*n + j] += A[k*m + i] * B[k*n + j];
 *     B[i*n + j] *= alpha;
 *   }
 *
 * Implementation
 * --------------
 *  - outer loop over i ascending; at step i the rows k > i that are read are
 *    written only later (at step k), so no copy of B is necessary;
 *  - each B row is processed in blocks of 4 columns with AVX2 (ymm), the
 *    n & 3 remaining columns are handled with scalar SSE2 doubles;
 *  - multiplication and addition are always separate instructions (never FMA)
 *    so that the two roundings of the C expression are reproduced;
 *  - alpha is kept ONLY in %ymm14 (lane 0 is used by the scalar tail).
 *    Keeping it in %xmm0 is wrong: %ymm0 is the vector accumulator and would
 *    overwrite it.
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

        movq    %rdi, %rbx              /* rbx = m                       */
        movq    %rsi, %rbp              /* rbp = n                       */
        movq    %rcx, %r15              /* r15 = &B[i*n]  (row i of B)   */
        leaq    (,%rdi,8), %r13         /* r13 = 8*m : A row stride      */
        leaq    (,%rsi,8), %r12         /* r12 = 8*n : B row stride      */
        leaq    (%rdx,%r13), %r14       /* r14 = &A[(i+1)*m + i], i = 0  */
        vbroadcastsd %xmm0, %ymm14      /* alpha in all 4 lanes          */
        xorl    %edi, %edi              /* i = 0                         */

.Liloop:
        cmpq    %rbx, %rdi
        jge     .Ldone

        /* kcount = m - i - 1  (number of k iterations for this i) */
        movq    %rbx, %rsi
        subq    %rdi, %rsi
        decq    %rsi

        /* ------------- vector path: n >> 2 blocks of 4 columns -------- */
        movq    %rbp, %r9
        shrq    $2, %r9                 /* r9 = n4                        */
        testq   %r9, %r9
        je      .Lvec_done
        movq    %r15, %r8               /* r8 = pB = &B[i*n + j]          */

.Lvec:
        vmovupd (%r8), %ymm0            /* acc = B[i, j..j+3]             */
        movq    %r14, %rax              /* rax = &A[(i+1)*m + i]          */
        leaq    (%r8,%r12), %rcx        /* rcx = &B[(i+1)*n + j]          */
        movq    %rsi, %r10              /* r10 = kcount                   */
        testq   %r10, %r10
        je      .Lkvec_done

.Lkvec:
        vbroadcastsd (%rax), %ymm1      /* A[k][i] -> 4 lanes             */
        vmovupd (%rcx), %ymm2           /* B[k, j..j+3]                   */
        vmulpd  %ymm2, %ymm1, %ymm1     /* prod = A * B  (rounded here)   */
        vaddpd  %ymm1, %ymm0, %ymm0     /* acc += prod   (rounded here)   */
        addq    %r13, %rax              /* next A row  (+ 8*m)            */
        addq    %r12, %rcx              /* next B row  (+ 8*n)            */
        decq    %r10
        jne     .Lkvec

.Lkvec_done:
        vmulpd  %ymm14, %ymm0, %ymm0    /* acc *= alpha                   */
        vmovupd %ymm0, (%r8)            /* store B[i, j..j+3]             */
        addq    $32, %r8
        decq    %r9
        jne     .Lvec

.Lvec_done:
        /* ------------- scalar tail: n & 3 columns --------------------- */
        movq    %rbp, %r10
        andq    $3, %r10                /* r10 = ntail                    */
        testq   %r10, %r10
        je      .Ltail_done
        leaq    (,%r10,8), %r8          /* 8 * ntail                      */
        movq    %r12, %r9               /* 8*n                           */
        subq    %r8, %r9                /* 8*(n - ntail)                  */
        leaq    (%r15,%r9), %r8         /* r8 = &B[i*n + (n - ntail)]     */

.Ltail:
        vmovsd  (%r8), %xmm3            /* s = B[i][j]                    */
        movq    %r14, %rax              /* &A[(i+1)*m + i]                */
        leaq    (%r8,%r12), %rcx        /* &B[(i+1)*n + j]                */
        movq    %rsi, %r11              /* kcount                         */
        testq   %r11, %r11
        je      .Lktail_done

.Lktail:
        vmovsd  (%rax), %xmm1
        vmulsd  (%rcx), %xmm1, %xmm1    /* A[k][i] * B[k][j]              */
        vaddsd  %xmm1, %xmm3, %xmm3     /* s += prod                      */
        addq    %r13, %rax
        addq    %r12, %rcx
        decq    %r11
        jne     .Lktail

.Lktail_done:
        vmulsd  %xmm14, %xmm3, %xmm3    /* s *= alpha (lane 0 of ymm14)   */
        vmovsd  %xmm3, (%r8)
        addq    $8, %r8
        decq    %r10
        jne     .Ltail

.Ltail_done:
        /* next i: next B row, next A column, next counter */
        addq    %r12, %r15              /* &B[(i+1)*n]                    */
        addq    %r13, %r14              /* + 8*m  (one A row)             */
        addq    $8, %r14                /* + 8    (one A column)          */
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
