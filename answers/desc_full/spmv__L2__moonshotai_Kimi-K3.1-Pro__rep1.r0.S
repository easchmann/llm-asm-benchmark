    .text
    .globl spmv
    .type spmv, @function
spmv:
    /* Arguments:
       rdi = nrows, rsi = ncols (unused), rdx = rowptr,
       rcx = col, r8 = val, r9 = x, 8(%rsp) = y. */
    movq    8(%rsp), %r10          /* y */
    movq    (%rdx), %r11           /* current nonzero position */

.Lrow_loop:
    xorpd   %xmm0, %xmm0           /* row sum = 0.0 */
    movq    8(%rdx), %rax          /* end = rowptr[i+1] */
    cmpq    %r11, %rax
    je      .Lstore_row             /* empty row */

.Lnnz_loop:
    movq    (%rcx,%r11,8), %rsi    /* column index */
    movsd   (%r8,%r11,8), %xmm1    /* val[position] */
    mulsd   (%r9,%rsi,8), %xmm1    /* val[position] * x[column] */
    addsd   %xmm1, %xmm0
    incq    %r11
    cmpq    %r11, %rax
    jne     .Lnnz_loop

.Lstore_row:
    movsd   %xmm0, (%r10)
    addq    $8, %r10
    addq    $8, %rdx               /* advance to rowptr[i+1] */
    decq    %rdi
    jne     .Lrow_loop

    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
