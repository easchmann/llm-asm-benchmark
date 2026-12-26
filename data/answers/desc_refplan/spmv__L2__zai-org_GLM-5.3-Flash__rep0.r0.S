# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Computes y = M*x for a CSR matrix M.
#
# Register usage (System V AMD64):
#   rdi = nrows   rsi = ncols   rdx = rowptr   rcx = col
#   r8  = val     r9  = x       8(%rsp) = y
#
# Internal:
#   rdi: remaining row count
#   rdx: points at rowptr[i]   (advanced by 8 per row)
#   r10: points at y[i]        (advanced by 8 per row)
#   rax: k (current nonzero index)
#   rsi: end index rowptr[i+1]
#   r11: col[k]
#   xmm0: row accumulator, xmm1: scratch
#
# Only caller-saved registers are used; no stack frame is required
# apart from reading the 7th argument.

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    # 7th argument (y) is at 8(%rsp): slot 0 is the return address.
    movq    8(%rsp), %r10

    # Handle nrows >= 1 always, but be safe if nrows were 0.
    testq   %rdi, %rdi
    je      .Ldone

.Lrow_loop:
    # k    = rowptr[i]
    # end  = rowptr[i+1]
    movq    (%rdx), %rax                # k
    movq    8(%rdx), %rsi               # end
    vxorpd  %xmm0, %xmm0, %xmm0         # sum = 0.0

    cmpq    %rsi, %rax                  # empty row?
    jae     .Lstore

.Lnz_loop:
    movq    (%rcx,%rax,8), %r11         # r11 = col[k]
    vmovsd  (%r9,%r11,8), %xmm1         # xmm1 = x[col[k]]
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1  # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0         # sum += xmm1
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lnz_loop

.Lstore:
    vmovsd  %xmm0, (%r10)               # y[i] = sum (always written)
    addq    $8, %rdx                    # advance rowptr pointer
    addq    $8, %r10                    # advance y pointer
    decq    %rdi
    jne     .Lrow_loop

.Ldone:
    ret
    .size spmv, .-spmv
