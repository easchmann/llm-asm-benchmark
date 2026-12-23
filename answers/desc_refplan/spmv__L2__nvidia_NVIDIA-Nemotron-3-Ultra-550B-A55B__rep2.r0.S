/*
 * Sparse matrix-vector multiplication (CSR format)
 * void spmv(long nrows, long ncols, const long *rowptr, const long *col,
 *           const double *val, const double *x, double *y)
 */

.section .text
.global spmv
.type spmv, @function

spmv:
    /* Load 7th argument (y) from stack */
    movq    8(%rsp), %r10           # y pointer

    /* rdi = nrows (loop counter) */
    /* rdx = rowptr */
    /* rcx = col */
    /* r8  = val */
    /* r9  = x */
    /* r10 = y */

    testq   %rdi, %rdi              # if nrows == 0, return
    jle     .Lreturn

.Louter_loop:
    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rdx), %rax            # k = rowptr[i]
    movq    8(%rdx), %rsi           # end = rowptr[i+1]

    /* Initialize sum = 0.0 */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* Check for empty row */
    cmpq    %rsi, %rax
    jge     .Lstore_sum             # if k >= end, row is empty

.Linner_loop:
    /* r11 = col[k] */
    movq    (%rcx, %rax, 8), %r11

    /* Load val[k] and multiply by x[col[k]], accumulate */
    vmovsd  (%r8, %rax, 8), %xmm1           # xmm1 = val[k]
    vmulsd  (%r9, %r11, 8), %xmm1, %xmm1    # xmm1 *= x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0             # sum += xmm1

    /* Next nonzero */
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Linner_loop

.Lstore_sum:
    /* Store result y[i] = sum */
    vmovsd  %xmm0, (%r10)

    /* Advance to next row */
    addq    $8, %rdx              # rowptr += 1 element (8 bytes)
    addq    $8, %r10              # y += 1 element (8 bytes)
    decq    %rdi                  # nrows--
    jne     .Louter_loop

.Lreturn:
    ret

.size spmv, .-spmv
