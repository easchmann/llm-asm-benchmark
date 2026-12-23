/* spmv: y = A*x for a CSR sparse matrix.
 *
 * long nrows        -> rdi (also used as the remaining-row counter)
 * long ncols        -> rsi (unused; row lengths come from rowptr)
 * const long *rowptr-> rdx (advanced by 8 each row; points at rowptr[i])
 * const long *col   -> rcx
 * const double *val -> r8
 * const double *x   -> r9
 * double *y         -> on stack at 8(%rsp), loaded into r10 (advanced by 8)
 *
 * rax = k (current nonzero index), rsi = rowptr[i+1] (end index),
 * r11 = col[k], xmm0 = row sum, xmm1 = temporary.
 * Only caller-saved registers are used.
 */

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10          /* load y (7th argument) */
    testq   %rdi, %rdi
    jle     .Ldone

.Lrow:
    movq    (%rdx), %rax           /* k   = rowptr[i]   */
    movq    8(%rdx), %rsi          /* end = rowptr[i+1] */
    vxorpd  %xmm0, %xmm0, %xmm0    /* s = 0.0           */
    cmpq    %rsi, %rax
    jge     .Lstore                /* empty row: store 0.0 */

.Linner:
    movq    (%rcx,%rax,8), %r11    /* r11 = col[k]      */
    vmovsd  (%r8,%rax,8), %xmm1    /* xmm1 = val[k]     */
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1   /* val[k] * x[col[k]] */
    vaddsd  %xmm1, %xmm0, %xmm0    /* s += product      */
    incq    %rax                   /* k++               */
    cmpq    %rsi, %rax
    jl      .Linner

.Lstore:
    vmovsd  %xmm0, (%r10)          /* y[i] = s          */
    addq    $8, %rdx               /* rowptr++          */
    addq    $8, %r10               /* y++               */
    decq    %rdi                   /* nrows--           */
    jne     .Lrow

.Ldone:
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
