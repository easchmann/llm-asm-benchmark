    .text
    .globl mvt
    .type mvt, @function
mvt:
    /*
     * Visit A one row at a time.  Besides computing the dot product for
     * x1[i], row i contributes A[i][j] * y_2[i] to every x2[j].
     *
     * r10 = pointer to the current row of A
     * r11 = current row index i
     */
    movq    %r9, %r10
    xorl    %r11d, %r11d

.Lmvt_row:
    movsd   (%rsi,%r11,8), %xmm0       /* x1[i] accumulator */
    movsd   (%r8,%r11,8), %xmm2        /* y_2[i] */
    xorl    %eax, %eax                 /* j = 0 */

.Lmvt_column:
    movsd   (%r10,%rax,8), %xmm1       /* A[i][j] */

    /* x1[i] += A[i][j] * y_1[j] */
    movsd   %xmm1, %xmm3
    mulsd   (%rcx,%rax,8), %xmm3
    addsd   %xmm3, %xmm0

    /* x2[j] += A[i][j] * y_2[i] */
    mulsd   %xmm2, %xmm1
    movsd   (%rdx,%rax,8), %xmm3
    addsd   %xmm1, %xmm3
    movsd   %xmm3, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lmvt_column

    movsd   %xmm0, (%rsi,%r11,8)

    leaq    (%r10,%rdi,8), %r10        /* advance by n doubles */
    incq    %r11
    cmpq    %rdi, %r11
    jb      .Lmvt_row

    ret
    .size mvt, .-mvt

    .section .note.GNU-stack,"",@progbits
