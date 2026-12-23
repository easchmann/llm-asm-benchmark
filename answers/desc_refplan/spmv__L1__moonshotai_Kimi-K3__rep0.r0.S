# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 argument locations:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8 = val, r9 = x, y on stack at 8(%rsp) on entry.
#
# Register use inside:
#   rdi = remaining rows, rdx -> &rowptr[i], r10 -> &y[i],
#   rax = k, rsi = end = rowptr[i+1], r11 = col[k],
#   xmm0 = row sum, xmm1 = temporary.
# Only caller-saved registers are used.

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10          # load y (7th argument, on the stack)
    testq   %rdi, %rdi
    jle     .Ldone                 # (spec says nrows >= 1; be safe anyway)

.Lrow_loop:
    movq    (%rdx), %rax           # k   = rowptr[i]
    movq    8(%rdx), %rsi          # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0    # sum = 0.0
    cmpq    %rsi, %rax
    jge     .Lstore                # empty row: y[i] = 0.0

.Linner_loop:
    movq    (%rcx,%rax,8), %r11    # r11 = col[k]
    vmovsd  (%r8,%rax,8), %xmm1    # xmm1 = val[k]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0    # sum += product
    incq    %rax                   # k++
    cmpq    %rsi, %rax
    jl      .Linner_loop           # while k < end

.Lstore:
    vmovsd  %xmm0, (%r10)          # y[i] = sum
    addq    $8, %rdx               # advance &rowptr[i]
    addq    $8, %r10               # advance &y[i]
    decq    %rdi
    jnz     .Lrow_loop

.Ldone:
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
