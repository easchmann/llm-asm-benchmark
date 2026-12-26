.text
.globl spmv
.type spmv, @function
spmv:
    /* Load y pointer (7th argument) from stack */
    movq    8(%rsp), %r10

    /* Test if nrows > 0 */
    testq   %rdi, %rdi
    jle     .Lreturn

.Louter_loop:
    /* rdi = remaining rows */
    /* rdx = &rowptr[i] */
    /* r10 = &y[i] */

    /* k = rowptr[i] */
    movq    (%rdx), %rax

    /* end = rowptr[i+1] (overwrite rsi which held ncols) */
    movq    8(%rdx), %rsi

    /* sum = 0.0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* Compare k and end */
    cmpq    %rsi, %rax
    jge     .Lstore_sum

.Linner_loop:
    /* r11 = col[k] */
    movq    (%rcx,%rax,8), %r11

    /* xmm1 = val[k] */
    vmovsd  (%r8,%rax,8), %xmm1

    /* xmm1 *= x[col[k]] */
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1

    /* sum += xmm1 */
    vaddsd  %xmm1, %xmm0, %xmm0

    /* k++ */
    incq    %rax

    /* while k < end */
    cmpq    %rsi, %rax
    jl      .Linner_loop

.Lstore_sum:
    /* y[i] = sum */
    vmovsd  %xmm0, (%r10)

    /* Advance to next row */
    addq    $8, %rdx      /* rowptr[i+1] */
    addq    $8, %r10      /* y[i+1] */
    decq    %rdi          /* remaining rows-- */
    jne     .Louter_loop

.Lreturn:
    ret
.size spmv, .-spmv
