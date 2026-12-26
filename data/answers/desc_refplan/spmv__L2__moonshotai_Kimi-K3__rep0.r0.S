    .text
    .globl spmv
    .type spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
# r8 = val, r9 = x, y on stack at 8(%rsp)
spmv:
    movq    8(%rsp), %r10           # r10 = y

.Lrow_loop:
    testq   %rdi, %rdi
    jle     .Ldone
    movq    (%rdx), %rax            # k   = rowptr[i]
    movq    8(%rdx), %rsi           # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0

.Linner_loop:
    cmpq    %rsi, %rax              # while (k < end)
    jge     .Lrow_done
    movq    (%rcx,%rax,8), %r11     # r11 = col[k]
    vmovsd  (%r9,%r11,8), %xmm1     # xmm1 = x[col[k]]
    vmulsd  (%r8,%rax,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0     # sum += val[k] * x[col[k]]
    incq    %rax                    # k++
    jmp     .Linner_loop

.Lrow_done:
    vmovsd  %xmm0, (%r10)           # y[i] = sum (always written)
    addq    $8, %rdx                # rowptr++
    addq    $8, %r10                # y++
    decq    %rdi                    # nrows--
    jmp     .Lrow_loop

.Ldone:
    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
