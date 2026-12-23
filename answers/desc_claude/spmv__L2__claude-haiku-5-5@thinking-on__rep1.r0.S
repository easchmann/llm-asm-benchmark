# spmv: y = M * x for an nrows x ncols matrix in CSR format.
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 arguments:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8 = val, r9 = x, 8(%rsp) on entry = y
#
# Register use:
#   r10 = y, r11 = row index i, rax = nonzero index k,
#   rsi = end of row i, r12 = column index (callee-saved, preserved),
#   xmm0 = row accumulator, xmm1 = temporary product

    .text
    .globl spmv
    .type  spmv, @function

spmv:
    movq    8(%rsp), %r10          # r10 = y (7th argument, read before the push)
    pushq   %r12                   # preserve callee-saved r12
    xorl    %r11d, %r11d           # i = 0

.Lrow:
    cmpq    %rdi, %r11             # if i >= nrows, finish
    jge     .Ldone

    movq    (%rdx,%r11,8), %rax    # k    = rowptr[i]
    movq    8(%rdx,%r11,8), %rsi   # kend = rowptr[i+1]
    xorpd   %xmm0, %xmm0           # sum = 0.0

    cmpq    %rsi, %rax             # empty row: store zero
    jge     .Lstore

.Lnz:
    movq    (%rcx,%rax,8), %r12    # j = col[k]
    movsd   (%r8,%rax,8), %xmm1    # v = val[k]
    mulsd   (%r9,%r12,8), %xmm1    # v *= x[j]
    addsd   %xmm1, %xmm0           # sum += v
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lnz

.Lstore:
    movsd   %xmm0, (%r10,%r11,8)   # y[i] = sum
    incq    %r11
    jmp     .Lrow

.Ldone:
    popq    %r12
    ret

    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
