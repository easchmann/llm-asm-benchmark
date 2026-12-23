    .text
    .globl spmv
    .type  spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V argument registers:
#   rdi = nrows (used as row counter, decremented)
#   rsi = ncols (not needed after entry; reused as "end" position)
#   rdx = rowptr (advanced by 8 bytes per row, points at rowptr[i])
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y (7th argument), loaded into r10 and advanced by 8 bytes per row
#
# rax = k, current nonzero position
# rsi = end = rowptr[i+1]
# r11 = col[k]
# xmm0 = running row sum, xmm1 = temporary

spmv:
    movq    8(%rsp), %r10              # r10 = &y[0]

1:  # ---- row loop: rdi = rows left, rdx = &rowptr[i], r10 = &y[i] ----
    movq    (%rdx), %rax               # rax = k = rowptr[i]
    movq    8(%rdx), %rsi              # rsi = end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0        # sum = 0.0
    cmpq    %rsi, %rax
    jge     3f                         # empty row: just store 0.0

2:  # ---- nonzero loop: k from rowptr[i] to rowptr[i+1]-1 ----
    movq    (%rcx,%rax,8), %r11        # r11 = col[k]
    vmovsd  (%r8,%rax,8), %xmm1        # xmm1 = val[k]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1 # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0        # sum += val[k] * x[col[k]]
    incq    %rax                       # k++
    cmpq    %rsi, %rax
    jl      2b

3:  # ---- end of row: store result and advance row pointers ----
    vmovsd  %xmm0, (%r10)              # y[i] = sum (always written)
    addq    $8, %rdx                   # advance to rowptr[i+1]
    addq    $8, %r10                   # advance to y[i+1]
    decq    %rdi
    jg      1b

    ret

    .size  spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
