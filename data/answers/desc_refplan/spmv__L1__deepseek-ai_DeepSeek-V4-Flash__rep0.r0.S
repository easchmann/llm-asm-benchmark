/* spmv.S - CSR sparse matrix-vector product */
.text
.globl spmv
.type spmv, @function

spmv:
    /* Prologue: we don't modify rsp, but we need to access the stack for y */
    movq    (%rsp), %r10        /* y is at 8(%rsp) on entry, but we already have it? 
                                   Actually on System V, 7th arg is at 8(%rsp). */
    /* Wait: the stack layout on entry: 
       [rsp] = return address
       [rsp+8] = y pointer */
    movq    8(%rsp), %r10       /* Load y pointer from stack */

    /* rdi: remaining rows (nrows) */
    /* rdx: points to rowptr[i] */
    /* r10: points to y[i] */
    /* rax: k (current nonzero index) */

    testq   %rdi, %rdi          /* Check if nrows == 0 */
    jz      .Ldone

.Lrow_loop:
    /* Load rowptr[i] into rax (k) and rowptr[i+1] into rsi (end) */
    movq    (%rdx), %rax        /* k = rowptr[i] */
    movq    8(%rdx), %rsi       /* end = rowptr[i+1] */

    /* Initialize sum to 0.0 */
    xorpd   %xmm0, %xmm0        /* sum = 0.0 */

    cmpq    %rsi, %rax          /* Compare k and end */
    jge     .Lstore_row         /* If k >= end, empty row */

.Linner_loop:
    /* r11 = col[k] */
    movq    (%rcx,%rax,8), %r11 /* col[k] */

    /* Load val[k] */
    movsd   (%r8,%rax,8), %xmm1 /* val[k] */

    /* Multiply by x[col[k]] */
    mulsd   (%r9,%r11,8), %xmm1 /* val[k] * x[col[k]] */

    /* Add to sum */
    addsd   %xmm1, %xmm0

    /* Increment k */
    incq    %rax

    /* Check loop condition */
    cmpq    %rsi, %rax
    jl      .Linner_loop

.Lstore_row:
    /* Store sum to y[i] */
    movsd   %xmm0, (%r10)

    /* Advance pointers and counters */
    addq    $8, %rdx            /* rowptr pointer */
    addq    $8, %r10            /* y pointer */
    decq    %rdi                /* decrement remaining rows */
    jnz     .Lrow_loop

.Ldone:
    ret

.size spmv, .-spmv
.section .note.GNU-stack,"",@progbits
