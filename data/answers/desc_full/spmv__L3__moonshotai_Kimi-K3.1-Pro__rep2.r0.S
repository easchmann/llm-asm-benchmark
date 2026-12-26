    .text
    .globl spmv
    .type spmv, @function
spmv:
    /* The seventh argument, y, is at 8(%rsp). */
    movq    8(%rsp), %rax

.Lrow_loop:
    /* r10 = rowptr[i], r11 = rowptr[i+1]. */
    movq    (%rdx), %r10
    movq    8(%rdx), %r11
    addq    $8, %rdx

    /* sum = 0.0 */
    pxor    %xmm0, %xmm0

    /* Rows may be empty. */
    cmpq    %r11, %r10
    je      .Lrow_done

.Lnonzero_loop:
    /* sum += val[p] * x[col[p]] */
    movq    (%rcx,%r10,8), %rsi
    movsd   (%r8,%r10,8), %xmm1
    mulsd   (%r9,%rsi,8), %xmm1
    addsd   %xmm1, %xmm0

    incq    %r10
    cmpq    %r11, %r10
    jne     .Lnonzero_loop

.Lrow_done:
    movsd   %xmm0, (%rax)
    addq    $8, %rax

    decq    %rdi
    jne     .Lrow_loop

    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
