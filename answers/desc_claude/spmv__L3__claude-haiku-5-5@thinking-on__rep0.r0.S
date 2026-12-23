# spmv: y = A * x for a CSR matrix (scalar SSE2 implementation)
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 arguments:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,      7th argument y at 8(%rsp) on entry

    .text
    .globl spmv
    .type  spmv, @function
spmv:
    pushq   %rbx
    pushq   %r12
    # After two pushes, the 7th argument (y) is at 8 + 16 = 24(%rsp).
    movq    24(%rsp), %r10          # r10 = y
    xorq    %r11, %r11              # r11 = i = 0

.Lrow:
    cmpq    %rdi, %r11              # if i >= nrows, done
    jge     .Ldone

    movq    (%rdx,%r11,8), %r12     # k   = rowptr[i]
    movq    8(%rdx,%r11,8), %rbx    # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0            # sum = 0.0

    cmpq    %rbx, %r12              # empty row?
    jge     .Lstore

.Lnz:
    movq    (%rcx,%r12,8), %rax     # j = col[k]
    movsd   (%r8,%r12,8), %xmm1     # v = val[k]
    mulsd   (%r9,%rax,8), %xmm1     # v *= x[j]
    addsd   %xmm1, %xmm0            # sum += v
    incq    %r12                    # k++
    cmpq    %rbx, %r12
    jl      .Lnz

.Lstore:
    movsd   %xmm0, (%r10,%r11,8)    # y[i] = sum
    incq    %r11
    jmp     .Lrow

.Ldone:
    popq    %r12
    popq    %rbx
    ret

    .size  spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
