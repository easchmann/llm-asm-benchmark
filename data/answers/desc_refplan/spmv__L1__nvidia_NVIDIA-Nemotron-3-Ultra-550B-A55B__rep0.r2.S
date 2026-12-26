/* spmv.S - Sparse matrix-vector multiply in CSR format */

/* void spmv(long nrows, long ncols, const long *rowptr,
 *           const long *col, const double *val,
 *           const double *x, double *y)
 *
 * System V AMD64 calling convention:
 *   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
 *   r8  = val,   r9  = x,       [rsp+8] = y (7th argument)
 */
.text
.globl spmv
.type spmv,@function
spmv:
    /* Load the 7th argument (y) from the stack */
    movq    8(%rsp), %r10          # r10 = y (output vector)

    /* Outer loop over rows: rdi = remaining rows */
    testq   %rdi, %rdi
    jz      .Lreturn               # nrows >= 1 per spec, but safe

.Louter:
    /* rdx points at rowptr[i] */
    movq    8(%rdx), %rsi          # rsi = rowptr[i+1] (end index)
    movq    (%rdx), %rax           # rax = rowptr[i]   (start index k)
    xorpd   %xmm0, %xmm0           # xmm0 = 0.0 (row sum)

    cmpq    %rax, %rsi
    jle     .Lstore                # empty row: skip inner loop (end <= start)

.Linner:
    movq    (%rcx,%rax,8), %r11    # r11 = col[k]
    movsd   (%r8,%rax,8), %xmm1    # xmm1 = val[k]
    mulsd   (%r9,%r11,8), %xmm1    # xmm1 *= x[col[k]]
    addsd   %xmm1, %xmm0           # sum += product
    incq    %rax                   # k++
    cmpq    %rsi, %rax             # compare k with end
    jl      .Linner                # while k < end

.Lstore:
    movsd   %xmm0, (%r10)          # y[i] = sum
    addq    $8, %rdx               # advance rowptr pointer
    addq    $8, %r10               # advance y pointer
    decq    %rdi                   # rows--
    jnz     .Louter                # next row

.Lreturn:
    ret
.size spmv, .-spmv
