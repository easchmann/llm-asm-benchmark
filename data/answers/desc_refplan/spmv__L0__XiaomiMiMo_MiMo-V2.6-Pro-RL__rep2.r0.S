# spmv: y = A * x for a CSR sparse matrix A (double values, long indices).
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y);
#
# System V AMD64 ABI:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col, r8 = val, r9 = x,
#   y = 7th argument -> 8(%rsp) on entry (return address at (%rsp)).
#
# Only caller-saved registers are used; no stack frame is needed.

    .text
    .globl spmv
    .type spmv, @function
    .align 16
spmv:
    movq    8(%rsp), %r10           # r10 = y (current &y[i])
                                    # rdi = rows remaining
                                    # rdx = &rowptr[i] (advances by 8)
                                    # rcx = col, r8 = val, r9 = x

.Lrow_loop:
    testq   %rdi, %rdi
    jle     .Ldone                  # no rows left

    movq    (%rdx), %rax            # rax = k = rowptr[i]
    movq    8(%rdx), %rsi           # rsi = end = rowptr[i + 1]
    xorpd   %xmm0, %xmm0            # s = 0.0  (always written to y[i])

    cmpq    %rsi, %rax
    jge     .Lstore                 # empty row -> y[i] = 0.0

    .align 16
.Linner:
    movq    (%rcx,%rax,8), %r11     # r11 = col[k]
    movsd   (%r8,%rax,8), %xmm1     # xmm1 = val[k]
    mulsd   (%r9,%r11,8), %xmm1     # xmm1 = val[k] * x[col[k]]
    addsd   %xmm1, %xmm0            # s += ...
    addq    $1, %rax                # ++k
    cmpq    %rsi, %rax
    jl      .Linner

.Lstore:
    movsd   %xmm0, (%r10)           # y[i] = s  (y undefined on entry: always store)
    addq    $8, %rdx                # next rowptr entry
    addq    $8, %r10                # next y entry
    subq    $1, %rdi
    jmp     .Lrow_loop

.Ldone:
    ret

    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
