    .text
    .globl spmv
    .type spmv, @function
    .p2align 4
spmv:
    /* System V arguments:
       rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
       r8  = val,   r9  = x,     8(%rsp) = y (7th argument) */

    movq    8(%rsp), %r10          /* r10 -> y[i] */

    testq   %rdi, %rdi             /* nrows >= 1, but be safe */
    jle     .Ldone

.Lrow:
    movq    (%rdx), %rax           /* rax = k = rowptr[i] */
    movq    8(%rdx), %rsi          /* rsi = end = rowptr[i+1] */
    pxor    %xmm0, %xmm0           /* sum = 0.0 */

    cmpq    %rsi, %rax
    jge     .Lstore                /* empty row -> store 0.0 */

.Lnnz:
    movq    (%rcx,%rax,8), %r11    /* r11 = col[k] */
    movsd   (%r8,%rax,8), %xmm1    /* xmm1 = val[k] */
    mulsd   (%r9,%r11,8), %xmm1    /* xmm1 *= x[col[k]] */
    addsd   %xmm1, %xmm0           /* sum += xmm1 */
    addq    $1, %rax               /* k++ */
    cmpq    %rsi, %rax
    jl      .Lnnz

.Lstore:
    movsd   %xmm0, (%r10)          /* y[i] = sum */
    addq    $8, %rdx               /* next rowptr entry */
    addq    $8, %r10               /* next y entry */
    subq    $1, %rdi               /* one less row */
    jg      .Lrow

.Ldone:
    ret

    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
