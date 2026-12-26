# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 arguments:
#   rdi = nrows
#   rsi = ncols             (unused; rowptr/col define the loop bounds)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y             (7th argument on the stack)
#
# Computes, for each row i:
#   y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]

    .text
    .globl  spmv
    .type   spmv, @function

spmv:
    # Save callee-saved registers we use.
    pushq   %r12
    pushq   %r13
    # y was passed on the stack; 2 pushes => it now sits at 16(%rsp).
    movq    16(%rsp), %r10          # %r10 = y

    xorl    %eax, %eax              # i = 0

.Lrow_loop:
    movq    (%rdx,%rax,8), %r11     # k     = rowptr[i]
    movq    8(%rdx,%rax,8), %r12    # end   = rowptr[i+1]
    pxor    %xmm0, %xmm0            # s     = 0.0
    cmpq    %r12, %r11
    jae     .Lstore                 # empty row -> y[i] = 0.0

.Lnz_loop:
    movq    (%rcx,%r11,8), %r13     # j     = col[k]
    movsd   (%r8,%r11,8), %xmm1     # v     = val[k]
    mulsd   (%r9,%r13,8), %xmm1     # v    *= x[j]
    addsd   %xmm1, %xmm0            # s    += v
    incq    %r11                    # k++
    cmpq    %r12, %r11
    jb      .Lnz_loop

.Lstore:
    movsd   %xmm0, (%r10,%rax,8)    # y[i]  = s
    incq    %rax                    # i++
    cmpq    %rdi, %rax
    jb      .Lrow_loop

    popq    %r13
    popq    %r12
    ret

    .size   spmv, .-spmv
