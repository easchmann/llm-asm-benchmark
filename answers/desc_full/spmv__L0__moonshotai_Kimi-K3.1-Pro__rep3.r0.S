        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        /* The seventh argument, y, is passed on the stack. */
        movq    8(%rsp), %r10

        testq   %rdi, %rdi
        jle     .Lspmv_return

        .p2align 4
.Lspmv_row_loop:
        movq    (%rdx), %r11          /* k = rowptr[i] */
        movq    8(%rdx), %rsi         /* row_end = rowptr[i + 1] */
        addq    $8, %rdx

        xorpd   %xmm0, %xmm0          /* s = 0.0 */
        cmpq    %rsi, %r11
        jge     .Lspmv_row_done       /* empty row */

        .p2align 4
.Lspmv_nonzero_loop:
        movq    (%rcx,%r11,8), %rax   /* column index */
        movsd   (%r8,%r11,8), %xmm1   /* val[k] */
        mulsd   (%r9,%rax,8), %xmm1   /* val[k] * x[col[k]] */
        addsd   %xmm1, %xmm0

        incq    %r11
        cmpq    %rsi, %r11
        jl      .Lspmv_nonzero_loop

.Lspmv_row_done:
        movsd   %xmm0, (%r10)         /* y[i] = s */
        addq    $8, %r10

        decq    %rdi
        jne     .Lspmv_row_loop

.Lspmv_return:
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
