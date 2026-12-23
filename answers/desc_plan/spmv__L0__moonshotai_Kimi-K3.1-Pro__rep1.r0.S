    .text
    .globl spmv
    .type spmv, @function
spmv:
    /* Load the stack argument and form the end pointer for y. */
    movq    8(%rsp), %r10
    leaq    (%r10,%rdi,8), %rdi

    /* This also makes an accidental nrows == 0 call harmless. */
    cmpq    %rdi, %r10
    je      .Lspmv_done

.Lspmv_row:
    movq    0(%rdx), %rax       /* k = rowptr[i] */
    movq    8(%rdx), %rsi       /* k_end = rowptr[i + 1] */
    pxor    %xmm0, %xmm0        /* s = 0.0 */

    cmpq    %rsi, %rax
    jge     .Lspmv_store        /* Empty row */

.Lspmv_inner:
    movq    (%rcx,%rax,8), %r11 /* col[k] */
    movsd   (%r8,%rax,8), %xmm1 /* val[k] */
    mulsd   (%r9,%r11,8), %xmm1 /* val[k] * x[col[k]] */
    addsd   %xmm1, %xmm0

    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lspmv_inner

.Lspmv_store:
    movsd   %xmm0, (%r10)
    addq    $8, %rdx
    addq    $8, %r10
    cmpq    %rdi, %r10
    jne     .Lspmv_row

.Lspmv_done:
    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
