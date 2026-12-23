# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# y = M x, M in CSR format.
# System V AMD64: nrows=rdi, ncols=rsi, rowptr=rdx, col=rcx,
#                 val=r8, x=r9, y=8(%rsp)

    .text
    .globl spmv
    .type  spmv, @function

spmv:
    /* Load y (7th argument, on the stack) into r10. */
    movq    8(%rsp), %r10

.Lrow_loop:
    /* Any rows left? */
    testq   %rdi, %rdi
    je      .Ldone

    /* k = rowptr[i]; end = rowptr[i+1] */
    movq    (%rdx), %rax        /* rax = k, current nonzero position */
    movq    8(%rdx), %rsi       /* rsi = end (ncols in rsi not needed anymore) */

    /* sum = 0.0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* If the row is empty, skip the inner loop (y[i] gets 0.0). */
    cmpq    %rsi, %rax
    jae     .Lstore

.Lnz_loop:
    /* r11 = col[k] */
    movq    (%rcx,%rax,8), %r11

    /* xmm1 = val[k] */
    vmovsd  (%r8,%rax,8), %xmm1
    /* xmm1 = val[k] * x[col[k]] */
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1
    /* sum += product */
    vaddsd  %xmm1, %xmm0, %xmm0

    /* k++, loop while k < end */
    addq    $1, %rax
    cmpq    %rsi, %rax
    jb      .Lnz_loop

.Lstore:
    /* y[i] = sum */
    vmovsd  %xmm0, (%r10)

    /* Advance to the next row pointer and the next output element. */
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jne     .Lrow_loop

.Ldone:
    ret
    .size spmv, .-spmv
