    .text
    .globl  spmv
    .type   spmv, @function
    .p2align 4

spmv:
    movq    8(%rsp), %r10       /* y is the seventh argument */

    testq   %rdi, %rdi
    jle     .Lreturn

.Lrow_loop:
    /* rax = rowptr[i], rsi = rowptr[i + 1] */
    movq    (%rdx), %rax
    movq    8(%rdx), %rsi

    xorpd   %xmm0, %xmm0        /* s = 0.0 */

    cmpq    %rsi, %rax
    jge     .Lrow_done

    .p2align 4
.Lnnz_loop:
    movq    (%rcx,%rax,8), %r11 /* r11 = col[k] */

    movsd   (%r8,%rax,8), %xmm1 /* xmm1 = val[k] */
    mulsd   (%r9,%r11,8), %xmm1 /* xmm1 *= x[col[k]] */
    addsd   %xmm1, %xmm0        /* s += product */

    incq    %rax                /* ++k */
    cmpq    %rsi, %rax
    jl      .Lnnz_loop

.Lrow_done:
    movsd   %xmm0, (%r10)       /* y[i] = s; always written */

    addq    $8, %rdx            /* advance rowptr pointer */
    addq    $8, %r10            /* advance y pointer */
    decq    %rdi                /* --nrows */
    jne     .Lrow_loop

.Lreturn:
    ret

    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
