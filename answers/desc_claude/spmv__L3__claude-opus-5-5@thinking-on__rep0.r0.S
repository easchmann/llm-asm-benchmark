# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# SysV: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x, 8(%rsp)=y
#
# Register use:
#   rdi = remaining rows (count down)
#   rdx = pointer to rowptr[i] (advances)
#   r10 = pointer to y[i]      (advances)
#   r11 = k (current nonzero index)
#   rsi = end index rowptr[i+1] (ncols is not needed)
#   rax = column index temporary

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10          # y
    testq   %rdi, %rdi
    jle     .Ldone

.Lrow:
    movq    (%rdx), %r11           # k = rowptr[i]
    movq    8(%rdx), %rsi          # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0           # sum = 0.0
    cmpq    %rsi, %r11
    jge     .Lstore

.Linner:
    movq    (%rcx,%r11,8), %rax    # j = col[k]
    movsd   (%r8,%r11,8), %xmm1    # v = val[k]
    mulsd   (%r9,%rax,8), %xmm1    # v * x[j]
    addsd   %xmm1, %xmm0           # sum += v * x[j]
    incq    %r11
    cmpq    %rsi, %r11
    jl      .Linner

.Lstore:
    movsd   %xmm0, (%r10)          # y[i] = sum
    addq    $8, %rdx
    addq    $8, %r10
    decq    %rdi
    jnz     .Lrow

.Ldone:
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
