    .text
    .globl  spmv
    .type   spmv, @function

/*
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 *
 * System V AMD64 registers:
 *   rdi = nrows        rsi = ncols
 *   rdx = rowptr       rcx = col
 *   r8  = val          r9  = x
 *   16(%rsp) after two pushes = y  (7th argument on the stack)
 *
 * Register usage in the loop:
 *   r10 = i (row index)
 *   r12 = k (current nonzero index, carried from previous row)
 *   rax = k_end = rowptr[i+1]
 *   r11 = scratch (column index)
 *   rbx = y
 *   xmm0 = row accumulator s, xmm1 = scratch product
 */
spmv:
    push    %rbx
    push    %r12

    /* y is the 7th argument: at 8(%rsp) on entry, now 16(%rsp) */
    mov     16(%rsp), %rbx

    /* k = rowptr[0] */
    mov     (%rdx), %r12

    /* i = 0 */
    xor     %r10, %r10

.Lrow_loop:
    /* s = 0.0 */
    xorpd   %xmm0, %xmm0

    /* k_end = rowptr[i+1] */
    mov     8(%rdx, %r10, 8), %rax

    /* if (rowptr[i+1] <= k) the row is empty; s is already 0.0 */
    cmp     %rax, %r12
    jae     .Lstore

.Lk_loop:
    /* c = col[k]   (long => 64-bit index) */
    mov     (%rcx, %r12, 8), %r11

    /* xmm1 = val[k] */
    movsd   (%r8, %r12, 8), %xmm1

    /* xmm1 *= x[c] */
    mulsd   (%r9, %r11, 8), %xmm1

    /* s += xmm1 */
    addsd   %xmm1, %xmm0

    /* k++ and loop while k < k_end */
    add     $1, %r12
    cmp     %rax, %r12
    jb      .Lk_loop

.Lstore:
    /* y[i] = s */
    movsd   %xmm0, (%rbx, %r10, 8)

    /* carry k = rowptr[i+1] into the next row iteration */
    mov     %rax, %r12

    /* i++ and loop while i != nrows */
    add     $1, %r10
    cmp     %rdi, %r10
    jne     .Lrow_loop

    pop     %r12
    pop     %rbx
    ret

    .size   spmv, .-spmv
