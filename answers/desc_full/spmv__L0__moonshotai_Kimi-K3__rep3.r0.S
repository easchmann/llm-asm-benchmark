    .text
    .globl  spmv
    .type   spmv, @function

# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 argument registers:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8 = val, r9 = x, y is the 7th argument at 8(%rsp).
#
# Register use inside the function:
#   rdi  = remaining row count (counted down to zero)
#   rdx  = pointer to rowptr[i]   (advanced by 8 per row)
#   r10  = pointer to y[i]        (advanced by 8 per row)
#   r11  = k  (current nonzero index)
#   rsi  = kend = rowptr[i+1]     (ncols is not needed)
#   rax  = scratch (col[k])
#   xmm0 = s (running sum), xmm1 = product scratch
#
# Only caller-saved registers are used; no stack frame is needed.

spmv:
    movq    8(%rsp), %r10           # load y (7th argument, on stack)
    testq   %rdi, %rdi
    jle     .Ldone                  # nothing to do if nrows <= 0

.Lrow:
    movq    (%rdx), %r11            # k    = rowptr[i]
    movq    8(%rdx), %rsi           # kend = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0     # s = 0.0
    cmpq    %rsi, %r11
    jge     .Lstore                 # empty row (k >= kend): store 0.0

.Linner:
    movq    (%rcx,%r11,8), %rax     # rax = col[k]
    vmovsd  (%r8,%r11,8), %xmm1     # xmm1 = val[k]
    vmulsd  (%r9,%rax,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0     # s += val[k] * x[col[k]]
    addq    $1, %r11                # k++
    cmpq    %rsi, %r11
    jl      .Linner                 # loop while k < kend

.Lstore:
    vmovsd  %xmm0, (%r10)           # y[i] = s
    addq    $8, %rdx                # advance rowptr pointer
    addq    $8, %r10                # advance y pointer
    subq    $1, %rdi
    jne     .Lrow                   # next row

.Ldone:
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
