/*
 * long cholesky(long n, double *A);
 *
 * System V AMD64 ABI:  n in %rdi, A in %rsi, return value in %rax.
 *
 * A is an n x n matrix stored row-major: element (i, j) is A[i*n + j].
 *
 * Reference semantics (floating point operation order preserved):
 *
 *   for (j = 0; j < n; j++) {
 *       double s = 0.0;
 *       for (k = 0; k < j; k++) s += A[j][k] * A[j][k];
 *       double d = A[j][j] - s;
 *       if (!(d > 0.0)) return j + 1;
 *       double L = sqrt(d);
 *       A[j][j] = L;
 *       for (i = j + 1; i < n; i++) {
 *           double t = 0.0;
 *           for (k = 0; k < j; k++) t += A[i][k] * A[j][k];
 *           A[i][j] = (A[i][j] - t) / L;
 *       }
 *   }
 *   return 0;
 *
 * Register usage:
 *   %rdi  n
 *   %rsi  &A[j][0]  (start of row j; advances by 8*n each column)
 *   %r8   j
 *   %r10  &A[j][j]  (diagonal element and k-loop end bound)
 *   %r11  &A[i][j]  (current element of the row loop)
 *   %r12  walking pointer in the k loops
 *   %r13  (i - j) * 8n  (byte offset from row j to row i)
 *   %r15  8 * n  (row stride in bytes)
 *   %rdx  number of rows left (n - j - 1)
 *   %xmm0 %xmm1 %xmm2 scratch, %xmm3 L = A[j][j]
 */

        .text
        .globl  cholesky
        .type   cholesky, @function
        .align  16
cholesky:
        pushq   %r12
        pushq   %r13
        pushq   %r15

        leaq    (,%rdi,8), %r15          /* r15 = 8*n, row stride in bytes */
        xorl    %r8d, %r8d               /* r8  = j = 0 */
                                       /* rsi = &A[0][0] = &A[j][0] */

.Lcol_loop:
        cmpq    %rdi, %r8
        jge     .Lsuccess                /* j == n: finished, return 0 */

        leaq    (%rsi,%r8,8), %r10       /* r10 = &A[j][j] */

        /* s = sum over k = 0 .. j-1 of A[j][k]^2 */
        xorpd   %xmm0, %xmm0             /* s = 0.0 */
        movq    %rsi, %r12               /* r12 = &A[j][0] */
.Lsq_loop:
        cmpq    %r10, %r12
        je      .Lsq_done
        movsd   (%r12), %xmm1            /* A[j][k] */
        mulsd   %xmm1, %xmm1             /* A[j][k] * A[j][k] */
        addsd   %xmm1, %xmm0
        addq    $8, %r12
        jmp     .Lsq_loop
.Lsq_done:

        /* d = A[j][j] - s; require d > 0.0 (NaN also fails) */
        movsd   (%r10), %xmm3            /* A[j][j] */
        subsd   %xmm0, %xmm3             /* d */
        xorpd   %xmm2, %xmm2             /* +0.0 */
        ucomisd %xmm2, %xmm3             /* compare d with 0.0 */
        jbe     .Lfail                   /* d <= 0.0 or unordered */

        sqrtsd  %xmm3, %xmm3             /* xmm3 = L = sqrt(d) */
        movsd   %xmm3, (%r10)            /* A[j][j] = L */

        /* rows i = j+1 .. n-1 */
        movq    %rdi, %rdx
        subq    %r8, %rdx
        decq    %rdx                     /* rdx = n - j - 1 */
        jle     .Lnext_col               /* no rows below the diagonal */

        movq    %r15, %r13               /* r13 = (i-j) * 8n */
        leaq    (%r10,%r15), %r11        /* r11 = &A[j+1][j] */

.Lrow_loop:
        /* t = sum over k = 0 .. j-1 of A[i][k] * A[j][k] */
        xorpd   %xmm0, %xmm0             /* t = 0.0 */
        movq    %rsi, %r12               /* r12 = &A[j][0] */
.Ldot_loop:
        cmpq    %r10, %r12
        je      .Ldot_done
        movsd   (%r12,%r13), %xmm1       /* A[i][k] */
        mulsd   (%r12), %xmm1            /* * A[j][k] */
        addsd   %xmm1, %xmm0
        addq    $8, %r12
        jmp     .Ldot_loop
.Ldot_done:

        movsd   (%r11), %xmm1            /* A[i][j] */
        subsd   %xmm0, %xmm1             /* A[i][j] - t */
        divsd   %xmm3, %xmm1             /* / L */
        movsd   %xmm1, (%r11)            /* A[i][j] = ... */

        addq    %r15, %r11               /* next row, same column */
        addq    %r15, %r13               /* i++ */
        decq    %rdx
        jnz     .Lrow_loop

.Lnext_col:
        addq    %r15, %rsi               /* rsi = &A[j+1][0] */
        incq    %r8                      /* j++ */
        jmp     .Lcol_loop

.Lfail:
        leaq    1(%r8), %rax             /* return j + 1 */
        jmp     .Lepilogue

.Lsuccess:
        xorl    %eax, %eax               /* return 0 */

.Lepilogue:
        popq    %r15
        popq    %r13
        popq    %r12
        ret

        .size   cholesky, .-cholesky

        .section .note.GNU-stack,"",@progbits
