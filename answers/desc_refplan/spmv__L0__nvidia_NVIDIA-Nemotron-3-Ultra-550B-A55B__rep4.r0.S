.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Load 7th argument (y) from stack */
    movq    8(%rsp), %r10

    /* Check if nrows == 0 (though spec says nrows >= 1) */
    testq   %rdi, %rdi
    jz      .Lreturn

.Louter_loop:
    /* k = rowptr[i] */
    movq    (%rdx), %rax
    /* end = rowptr[i+1] */
    movq    8(%rdx), %rsi
    /* sum = 0.0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* If k >= end, row is empty */
    cmpq    %rax, %rsi
    jle     .Lstore_sum

.Linner_loop:
    /* r11 = col[k] */
    movq    (%rcx,%rax,8), %r11
    /* xmm1 = val[k] */
    vmovsd  (%r8,%rax,8), %xmm1
    /* xmm1 *= x[col[k]] */
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1
    /* sum += product */
    vaddsd  %xmm1, %xmm0, %xmm0

    /* k++ */
    incq    %rax
    /* Loop while k < end */
    cmpq    %rax, %rsi
    jg      .Linner_loop

.Lstore_sum:
    /* y[i] = sum */
    vmovsd  %xmm0, (%r10)

    /* Advance to next row */
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jnz     .Louter_loop

.Lreturn:
    ret
.size spmv, .-spmv
