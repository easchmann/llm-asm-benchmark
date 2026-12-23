/*
 * Sparse matrix-vector multiply (CSR format)
 * void spmv(long nrows, long ncols, const long *rowptr,
 *           const long *col, const double *val,
 *           const double *x, double *y)
 *
 * System V AMD64 ABI: args in rdi, rsi, rdx, rcx, r8, r9, then stack.
 * y is the 7th argument at 8(%rsp) on entry.
 */
.section .text
.globl spmv
.type spmv, @function
spmv:
    /* Load output vector pointer y from stack */
    movq    8(%rsp), %r10          # r10 = y

    /* rdi = nrows (loop counter) */
    /* rdx = rowptr (advances by 8 per row) */
    /* r10 = y (advances by 8 per row) */
    /* rcx = col base */
    /* r8  = val base */
    /* r9  = x base */

.row_loop:
    testq   %rdi, %rdi
    je      .done

    /* Load rowptr[i] and rowptr[i+1] */
    movq    (%rdx), %rax           # rax = k = rowptr[i]
    movq    8(%rdx), %rsi          # rsi = end = rowptr[i+1]

    /* Zero accumulator */
    xorpd   %xmm0, %xmm0           # xmm0 = sum = 0.0

.inner_loop:
    cmpq    %rsi, %rax
    jge     .inner_done            # if k >= end, row done

    /* r11 = col[k] */
    movq    (%rcx, %rax, 8), %r11

    /* Load val[k] */
    movsd   (%r8, %rax, 8), %xmm1

    /* Multiply by x[col[k]] */
    mulsd   (%r9, %r11, 8), %xmm1

    /* Accumulate */
    addsd   %xmm1, %xmm0

    /* Next nonzero */
    incq    %rax
    jmp     .inner_loop

.inner_done:
    /* Store y[i] = sum */
    movsd   %xmm0, (%r10)

    /* Advance to next row */
    addq    $8, %rdx               # rowptr + 1
    addq    $8, %r10               # y + 1
    decq    %rdi                   # nrows--
    jmp     .row_loop

.done:
    ret
.size spmv, .-spmv
