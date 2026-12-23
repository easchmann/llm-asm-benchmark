/* spmv.S - Sparse matrix-vector product (CSR format) */
/* void spmv(long nrows, long ncols, const long *rowptr, const long *col, */
/*           const double *val, const double *x, double *y) */
/* System V AMD64 ABI register usage: */
/*   rdi = nrows */
/*   rsi = ncols */
/*   rdx = rowptr */
/*   rcx = col */
/*   r8  = val */
/*   r9  = x */
/*   [rsp+8] = y   (7th argument on stack) */

.section .text
.global spmv
.type spmv, @function
spmv:
    /* Save callee-saved register rbx (used for column index) */
    pushq   %rbx

    /* Load y (7th argument) from stack.
     * On entry: rsp -> return address, rsp+8 -> y.
     * After push %rbx: rsp -> rbx, rsp+8 -> return address, rsp+16 -> y.
     */
    movq    16(%rsp), %r10      /* r10 = y */

    /* rdi = nrows (loop counter) */
    /* rdx = rowptr (will be used as running pointer) */
    /* rcx = col base */
    /* r8  = val base */
    /* r9  = x base */
    /* r10 = y pointer (advances each row) */

    testq   %rdi, %rdi          /* if nrows == 0, nothing to do */
    jz      .Ldone

.Louter_loop:
    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rdx), %rax        /* rax = start = rowptr[i] */
    movq    8(%rdx), %rsi       /* rsi = end   = rowptr[i+1] */
    addq    $8, %rdx            /* advance rowptr pointer for next iteration */

    /* Initialize accumulator to 0.0 */
    xorpd   %xmm0, %xmm0

    /* Check for empty row */
    cmpq    %rax, %rsi
    jle     .Lstore_result      /* if start >= end, row is empty */

.Linner_loop:
    /* Load column index: col[k] */
    movq    (%rcx,%rax,8), %rbx     /* rbx = col[k] */

    /* Load x[col[k]] */
    movsd   (%r9,%rbx,8), %xmm1     /* xmm1 = x[col[k]] */

    /* Load val[k] */
    movsd   (%r8,%rax,8), %xmm2     /* xmm2 = val[k] */

    /* Multiply and accumulate */
    mulsd   %xmm1, %xmm2            /* xmm2 = val[k] * x[col[k]] */
    addsd   %xmm2, %xmm0            /* accumulator += product */

    /* Increment k and loop */
    incq    %rax
    cmpq    %rax, %rsi
    jg      .Linner_loop            /* while (k < end) */

.Lstore_result:
    /* Store result to y[i] */
    movsd   %xmm0, (%r10)
    addq    $8, %r10                /* advance y pointer */

    /* Decrement row counter and loop */
    decq    %rdi
    jnz     .Louter_loop

.Ldone:
    popq    %rbx
    ret
.size spmv, .-spmv
