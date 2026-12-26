/* spmv -- sparse matrix-vector product in CSR format
 *
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 argument locations:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     [rsp+8] = y   (7th argument, on stack)
 *
 * Register use inside the function:
 *   rax = k (running nonzero index)
 *   rsi = rowptr[i+1] (end of current row; ncols itself is unused)
 *   rdx = running rowptr pointer
 *   r10 = running y pointer
 *   r11 = scratch (col[k])
 *   rdi = remaining row count
 *   xmm0 = accumulator s, xmm1 = product val[k]*x[col[k]]
 *
 * Only scalar SSE2 is used; the additions are performed in exactly the
 * source order, so results are bit-identical to the straightforward C loop.
 */
    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10            /* r10 = y (7th argument passed on stack) */

    testq   %rdi, %rdi
    jle     .Ldone                   /* nothing to do if nrows <= 0          */

.Lrow_loop:
    movq    (%rdx), %rax             /* rax = k     = rowptr[i]              */
    movq    8(%rdx), %rsi            /* rsi = k_end = rowptr[i+1]            */
    xorps   %xmm0, %xmm0             /* s = 0.0                              */

    cmpq    %rsi, %rax
    jge     .Lstore                  /* empty row: y[i] = 0.0                */

.Linner_loop:
    movq    (%rcx,%rax,8), %r11      /* r11  = col[k]                        */
    movsd   (%r8,%rax,8), %xmm1      /* xmm1 = val[k]                        */
    mulsd   (%r9,%r11,8), %xmm1      /* xmm1 = val[k] * x[col[k]]            */
    addsd   %xmm1, %xmm0             /* s += val[k] * x[col[k]]              */
    incq    %rax                     /* k++                                  */
    cmpq    %rsi, %rax
    jl      .Linner_loop             /* while (k < rowptr[i+1])              */

.Lstore:
    movsd   %xmm0, (%r10)            /* y[i] = s                             */
    addq    $8, %r10                 /* advance y                            */
    addq    $8, %rdx                 /* advance rowptr                       */
    decq    %rdi                     /* one more row done                    */
    jne     .Lrow_loop

.Ldone:
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
