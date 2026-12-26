    .text
    .globl  spmv
    .type   spmv, @function

/* void spmv(long nrows, long ncols, const long *rowptr, const long *col,
             const double *val, const double *x, double *y)
 *
 * Arguments (System V ABI):
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,     y on stack at 8(%rsp) on entry
 *
 * Register usage (all caller-saved, nothing saved):
 *   rdi  = rows remaining (counts down)
 *   rdx  = &rowptr[i]          (advances 8 bytes per row)
 *   r10  = &y[i]               (advances 8 bytes per row; loaded from stack)
 *   rax  = k, current nonzero index
 *   rsi  = end = rowptr[i+1]   (ncols is not needed)
 *   r11  = col[k]
 *   xmm0 = row sum
 *   xmm1 = temporary for val[k] * x[col[k]]
 */
spmv:
    movq    8(%rsp), %r10          /* r10 = y */
    testq   %rdi, %rdi
    je      .Ldone

.Lrow:
    movq    (%rdx), %rax           /* k   = rowptr[i]   */
    movq    8(%rdx), %rsi          /* end = rowptr[i+1] */
    vxorpd  %xmm0, %xmm0, %xmm0    /* sum = 0.0 */
    cmpq    %rsi, %rax
    jge     .Lstore                /* empty row: y[i] = 0.0 */

.Linner:
    movq    (%rcx,%rax,8), %r11    /* r11 = col[k] */
    vmovsd  (%r8,%rax,8), %xmm1    /* xmm1 = val[k] */
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1  /* val[k] * x[col[k]] */
    vaddsd  %xmm1, %xmm0, %xmm0    /* sum += product */
    incq    %rax                   /* k++ */
    cmpq    %rsi, %rax
    jl      .Linner                /* while (k < end) */

.Lstore:
    vmovsd  %xmm0, (%r10)          /* y[i] = sum */
    addq    $8, %rdx               /* rowptr++ */
    addq    $8, %r10               /* y++ */
    decq    %rdi                   /* rows-- */
    jne     .Lrow

.Ldone:
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
