# -----------------------------------------------------------------------------
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
#   y = A * x   where A is nrows x ncols stored in CSR format.
#
# Registers (System V):
#   rdi = nrows
#   rsi = ncols
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rbp) = y
# -----------------------------------------------------------------------------

    .text
    .globl spmv
    .type spmv, @function

spmv:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # y is on the stack at 16(%rbp) (after pushing rbp, rbx, r12-r15)
    movq    16(%rbp), %r15     # r15 = y

    xorl    %r12d, %r12d       # r12 = row index i = 0

.Lrow_loop:
    cmpq    %rdi, %r12         # if (i >= nrows) done
    jge     .Ldone

    leaq    (%rdx,%r12,8), %r13   # r13 = &rowptr[i]
    movq    (%r13), %r13       # r13 = rowptr[i]
    movq    %r13, %r14         # r14 = rowptr[i]
    movq    8(%rdx,%r12,8), %r10  # r10 = rowptr[i+1]   (use tmp reg)

    # r14 = j (column index into col/val), r10 = end
    # Scalar reduction for this row
    xorpd   %xmm0, %xmm0       # sum = 0.0

.Lcol_loop:
    cmpq    %r10, %r14         # if (j >= rowptr[i+1]) exit
    jge     .Lstore

    movq    (%rcx,%r14,8), %rax    # rax = col[j]
    movsd   (%r8,%r14,8), %xmm1    # xmm1 = val[j]
    movsd   (%r9,%rax,8), %xmm2    # xmm2 = x[col[j]]
    mulsd   %xmm2, %xmm1           # xmm1 = val[j] * x[col[j]]
    addsd   %xmm1, %xmm0           # sum += ... 

    incq    %r14
    jmp     .Lcol_loop

.Lstore:
    movsd   %xmm0, (%r15,%r12,8)   # y[i] = sum
    incq    %r12
    jmp     .Lrow_loop

.Ldone:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size spmv, .-spmv
