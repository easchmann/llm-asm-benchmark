# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# CSR sparse matrix-vector product: y = M * x
#
# System V AMD64 calling convention:
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y   (7th argument, on the stack)
#
# GNU assembler, AT&T syntax, x86-64 Linux.

    .text
    .globl spmv
    .type  spmv, @function

spmv:
    /* Load 7th argument (y) from the stack before touching anything.
       It is located just above the return address. */
    mov    8(%rsp), %r10           /* %r10 = y */

    /* Register usage:
       %rdi : rows remaining (loop counter)
       %rdx : pointer into rowptr (currently at rowptr[i])
       %rcx : col base pointer
       %r8  : val base pointer
       %r9  : x base pointer
       %r10 : output pointer (current row of y)
       %r11 : end index of current row (rowptr[i+1])
       %rax : inner-loop index k / column index
       %rsi : column index scratch
       %xmm0: accumulator for current row
       %xmm1: product scratch                                   */

.Lrow_loop:
    /* Fetch start and end nonzero indices of the current row. */
    mov    (%rdx), %rax            /* %rax = rowptr[i]      (start index k) */
    mov    8(%rdx), %r11           /* %r11 = rowptr[i+1]    (end index)    */
    add    $8, %rdx                /* advance rowptr pointer to next row  */

    /* Accumulator = 0 (handles empty rows as well). */
    pxor   %xmm0, %xmm0

    /* Inner loop over nonzeros of this row: skip if row is empty. */
    cmp    %r11, %rax
    jge    .Lstore

.Lk_loop:
    /* c = col[k] */
    mov    (%rcx,%rax,8), %rsi
    /* s = val[k] */
    movsd  (%r8,%rax,8), %xmm1
    /* s *= x[c] */
    mulsd  (%r9,%rsi,8), %xmm1
    /* acc += s */
    addsd  %xmm1, %xmm0

    inc    %rax
    cmp    %r11, %rax
    jl     .Lk_loop

.Lstore:
    /* y[i] = accumulator */
    movsd  %xmm0, (%r10)
    add    $8, %r10

    /* Next row. nrows >= 1 is guaranteed. */
    dec    %rdi
    jnz    .Lrow_loop

    ret

    .size spmv, .-spmv
