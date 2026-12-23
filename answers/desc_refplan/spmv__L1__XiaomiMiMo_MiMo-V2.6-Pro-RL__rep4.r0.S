/*
 * void spmv(long nrows, long ncols,
 *           const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y);
 *
 * CSR SpMV: y[i] = sum_k val[k] * x[col[k]], k = rowptr[i] .. rowptr[i+1]-1
 *
 * System V AMD64 ABI:
 *   nrows -> rdi, ncols -> rsi, rowptr -> rdx, col -> rcx,
 *   val   -> r8,  x      -> r9,  y      -> 8(%rsp)
 */

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r10           /* r10 = y */
        testq   %rdi, %rdi
        jle     .Ldone                  /* nrows <= 0 (defensive) */

.Lrow:
        movq    (%rdx), %rax            /* rax = k = rowptr[i]        */
        movq    8(%rdx), %rsi           /* rsi = end = rowptr[i+1]    */
        pxor    %xmm0, %xmm0            /* sum = 0.0                  */
        cmpq    %rsi, %rax
        jge     .Lrow_done              /* empty row -> y[i] = 0.0    */

.Lnz:
        movq    (%rcx,%rax,8), %r11     /* r11 = col[k]               */
        movsd   (%r8,%rax,8), %xmm1     /* xmm1 = val[k]              */
        mulsd   (%r9,%r11,8), %xmm1     /* xmm1 *= x[col[k]]          */
        addsd   %xmm1, %xmm0            /* sum += xmm1                */
        addq    $1, %rax                /* k++                        */
        cmpq    %rsi, %rax
        jl      .Lnz

.Lrow_done:
        movsd   %xmm0, (%r10)           /* y[i] = sum                 */
        addq    $8, %rdx                /* rdx -> rowptr[i+1]         */
        addq    $8, %r10                /* r10 -> y[i+1]              */
        subq    $1, %rdi                /* nrows--                    */
        jg      .Lrow

.Ldone:
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
