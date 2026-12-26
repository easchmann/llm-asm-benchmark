# spmv: y = A * x for a CSR matrix (scalar SSE2, double precision)
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# Register use on entry (System V):
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8 = val, r9 = x, 8(%rsp) = y (7th argument)

    .text
    .globl spmv
    .type  spmv, @function

spmv:
    movq    8(%rsp), %r10           # r10 = y (must be read before any push)
    pushq   %rbx                    # callee-saved, used as scratch
    pushq   %r12                    # callee-saved, unused but kept symmetric

    testq   %rdi, %rdi              # if nrows <= 0, nothing to do
    jle     .Ldone

    xorq    %r11, %r11              # r11 = i = 0
    movq    (%rdx), %rax            # rax = k = rowptr[0]

.Lrow:
    movq    8(%rdx,%r11,8), %rsi    # rsi = end = rowptr[i+1]
    xorpd   %xmm0, %xmm0            # sum = 0.0
    cmpq    %rsi, %rax              # empty row?
    jge     .Lstore

.Lnz:
    movq    (%rcx,%rax,8), %rbx     # rbx = col[k]
    movsd   (%r8,%rax,8), %xmm1     # xmm1 = val[k]
    mulsd   (%r9,%rbx,8), %xmm1     # xmm1 *= x[col[k]]
    addsd   %xmm1, %xmm0            # sum += product
    incq    %rax                    # ++k
    cmpq    %rsi, %rax
    jl      .Lnz

.Lstore:
    movsd   %xmm0, (%r10,%r11,8)    # y[i] = sum
    movq    %rsi, %rax              # k = end (start of next row)
    incq    %r11                    # ++i
    cmpq    %rdi, %r11
    jl      .Lrow

.Ldone:
    popq    %r12
    popq    %rbx
    ret

    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
