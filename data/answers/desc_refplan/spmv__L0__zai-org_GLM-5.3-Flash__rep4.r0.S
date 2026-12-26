# spmv - sparse matrix (CSR) times dense vector, scalar implementation.
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V ABI:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8 = val, r9 = x, stack [8(%rsp)] = y (seventh argument)
#
# ncxols (rsi) is not needed in the loop body.

    .text
    .globl spmv

spmv:
    # load y (7th argument, first stack argument)
    movq    8(%rsp), %r10

    # rdi = number of remaining rows
    # (rdi already holds nrows)

.Lrow_loop:
    # k = rowptr[i]        -> (%rdx)
    movq    (%rdx), %rax
    # end = rowptr[i+1]    -> 8(%rdx)
    movq    8(%rdx), %rsi

    # sum = 0.0
    vxorpd  %xmm0, %xmm0, %xmm0

    # inner loop over the nonzeros of this row
    # while (k < end):
.Linner_loop:
    cmpq    %rsi, %rax
    jge     .Lrow_done              # empty row or all nonzeros consumed

    # r11 = col[k]
    movq    (%rcx,%rax,8), %r11
    # xmm1 = val[k] * x[col[k]]
    vmovsd  (%r9,%r11,8), %xmm1
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1
    # sum += xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rax
    jmp     .Linner_loop

.Lrow_done:
    # y[i] = sum (always written, even for empty rows)
    vmovsd  %xmm0, (%r10)

    # advance rowptr pointer and y pointer, next row
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jnz     .Lrow_loop

    ret
