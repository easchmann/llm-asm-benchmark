# spmv: y[i] = sum_k val[k] * x[col[k]] over CSR rows
#
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V arguments:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8 = val, r9 = x, 8(%rsp) on entry = y

    .text
    .globl spmv
    .type spmv, @function
spmv:
    movq    8(%rsp), %r10           # r10 = y (7th argument, read before pushes)
    pushq   %rbx                    # callee-saved: row end
    pushq   %r12                    # callee-saved: column index

    xorq    %r11, %r11              # i = 0

.Lrow:
    cmpq    %rdi, %r11              # if i >= nrows, done
    jge     .Ldone

    movq    (%rdx,%r11,8), %rax     # k   = rowptr[i]
    movq    8(%rdx,%r11,8), %rbx    # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0            # sum = 0.0

.Lnz:
    cmpq    %rbx, %rax              # if k >= end, row finished
    jge     .Lstore

    movq    (%rcx,%rax,8), %r12     # j = col[k]
    movsd   (%r8,%rax,8), %xmm1     # xmm1 = val[k]
    mulsd   (%r9,%r12,8), %xmm1     # xmm1 = val[k] * x[j]
    addsd   %xmm1, %xmm0            # sum += product
    incq    %rax                    # k++
    jmp     .Lnz

.Lstore:
    movsd   %xmm0, (%r10,%r11,8)    # y[i] = sum
    incq    %r11                    # i++
    jmp     .Lrow

.Ldone:
    popq    %r12
    popq    %rbx
    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
