# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V ABI:
#   nrows  -> rdi
#   ncols  -> rsi (unused)
#   rowptr -> rdx
#   col    -> rcx
#   val    -> r8
#   x      -> r9
#   y      -> 8(%rsp) on entry (7th argument)
#
# Register usage:
#   rdi - remaining rows
#   rdx - &rowptr[i], advances by 8 per row
#   r10 - &y[i],       advances by 8 per row
#   rax - k (nonzero index)
#   rsi - end = rowptr[i+1]
#   r11 - col[k]
#   xmm0 - row accumulator, xmm1 - temp

.text
.globl spmv
.type spmv, @function
spmv:
    movq    8(%rsp), %r10          # y

.Lrowloop:
    movq    (%rdx), %rax           # k     = rowptr[i]
    movq    8(%rdx), %rsi          # end   = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0    # sum = 0.0
    cmpq    %rsi, %rax
    jge     .Lstore                # empty row -> store 0.0

.Linnerloop:
    movq    (%rcx,%rax,8), %r11    # r11 = col[k]
    vmovsd  (%r8,%rax,8), %xmm1    # xmm1 = val[k]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0    # sum += product
    incq    %rax                   # k++
    cmpq    %rsi, %rax
    jl      .Linnerloop

.Lstore:
    vmovsd  %xmm0, (%r10)          # y[i] = sum
    addq    $8, %rdx               # advance rowptr pointer
    addq    $8, %r10               # advance y pointer
    decq    %rdi                   # remaining rows--
    jne     .Lrowloop

    ret
.size spmv, .-spmv
