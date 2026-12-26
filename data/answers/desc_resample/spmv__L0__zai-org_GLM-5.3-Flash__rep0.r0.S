# spmv - CSR sparse matrix-vector product.
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Register assignment (System V AMD64):
#   rdi = nrows           (caller arg)
#   rsi = ncols           (unused)
#   rdx = rowptr          (caller arg)
#   rcx = col             (caller arg)
#   r8  = val             (caller arg)
#   r9  = x               (caller arg)
#   y   = first stack argument (at 16(%rsp) after pushing rbx)
#
#   rax = pointer to current y element
#   r10 = row index i
#   r11 = nonzero index k
#   rbx = scratch (column index for current nonzero)
#   xmm0 = row accumulator s
#   xmm1 = product val[k] * x[col[k]]

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    pushq %rbx
    movq  16(%rsp), %rax        # y (return address at 8(%rsp), y at 16(%rsp))
    xorl  %r10d, %r10d          # i = 0
    movq  (%rdx), %r11          # k = rowptr[0]

.Louter:
    addq  $8, %rdx              # rdx = &rowptr[i+1]
    movq  (%rdx), %rsi          # end = rowptr[i+1]
    xorpd %xmm0, %xmm0          # s = 0.0

.Linner:
    cmpq  %rsi, %r11            # if (k >= end) break;
    jae   .Linner_done
    movq  (%rcx,%r11,8), %rbx   # col[k]
    movsd (%r9,%rbx,8), %xmm1   # x[col[k]]
    mulsd (%r8,%r11,8), %xmm1   # * val[k]
    addsd %xmm1, %xmm0          # s += val[k] * x[col[k]]
    incq  %r11
    jmp   .Linner

.Linner_done:
    movsd %xmm0, (%rax)         # y[i] = s
    addq  $8, %rax              # advance y pointer
    incq  %r10                  # i++
    cmpq  %r10, %rdi            # i < nrows ?
    jb    .Louter

    popq  %rbx
    ret
    .size spmv, .-spmv
