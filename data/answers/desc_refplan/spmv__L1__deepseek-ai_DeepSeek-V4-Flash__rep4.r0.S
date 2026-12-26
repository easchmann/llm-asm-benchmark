    .text
    .globl spmv
spmv:
    /* Load y pointer from stack (7th argument) */
    movq    8(%rsp), %r10

    /* Initialize row pointer */
    /* rdi = nrows (used as loop counter) */
    /* rdx = rowptr (advances by 8 bytes each row) */
    /* r10 = y (advances by 8 bytes each row) */

.Lrow_loop:
    /* if (rdi == 0) return */
    testq   %rdi, %rdi
    jz      .Ldone

    /* k = rowptr[i] */
    movq    (%rdx), %rax

    /* end = rowptr[i+1] */
    movq    8(%rdx), %rsi

    /* sum = 0.0 */
    xorpd   %xmm0, %xmm0

    /* inner loop: while (k < end) */
    cmpq    %rsi, %rax
    jge     .Lstore

.Linner_loop:
    /* load col[k] */
    movq    (%rcx, %rax, 8), %r11

    /* load val[k] */
    movsd   (%r8, %rax, 8), %xmm1

    /* load x[col[k]] */
    movsd   (%r9, %r11, 8), %xmm2

    /* multiply val[k] * x[col[k]] */
    mulsd   %xmm2, %xmm1

    /* add to sum */
    addsd   %xmm1, %xmm0

    /* k++ */
    incq    %rax

    /* check k < end */
    cmpq    %rsi, %rax
    jl      .Linner_loop

.Lstore:
    /* store sum to y[i] */
    movsd   %xmm0, (%r10)

    /* advance rowptr pointer */
    addq    $8, %rdx

    /* advance y pointer */
    addq    $8, %r10

    /* decrement row counter */
    decq    %rdi

    jmp     .Lrow_loop

.Ldone:
    ret
