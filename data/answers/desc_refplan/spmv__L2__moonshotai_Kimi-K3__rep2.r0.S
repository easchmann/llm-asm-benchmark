# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 argument registers:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     [rsp+8] (on entry) = y
#
# Register use inside the function (all caller-saved, nothing pushed):
#   rdi    remaining row count (counts down to 0)
#   rdx    &rowptr[i]      (advances by 8 per row)
#   r10    &y[i]           (advances by 8 per row)
#   rax    k               (current nonzero index)
#   rsi    end = rowptr[i+1]
#   r11    col[k]
#   xmm0   row sum
#   xmm1   temporary product

    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    movq    8(%rsp), %r10           # load y (7th argument, passed on stack)

.Lrowloop:
    testq   %rdi, %rdi
    jle     .Ldone                  # no rows left -> return

    movq    (%rdx), %rax            # k   = rowptr[i]
    movq    8(%rdx), %rsi           # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0

.Linner:
    cmpq    %rsi, %rax              # k < end ?
    jge     .Lrowdone               # (also handles empty rows)
    movq    (%rcx,%rax,8), %r11     # r11 = col[k]
    vmovsd  (%r8,%rax,8), %xmm1     # xmm1 = val[k]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1   # xmm1 = val[k] * x[col[k]]
    vaddsd  %xmm1, %xmm0, %xmm0     # sum += xmm1
    incq    %rax                    # k++
    jmp     .Linner

.Lrowdone:
    vmovsd  %xmm0, (%r10)           # y[i] = sum (always written)
    addq    $8, %rdx                # advance to rowptr[i+1]
    addq    $8, %r10                # advance to y[i+1]
    decq    %rdi                    # one row fewer
    jmp     .Lrowloop

.Ldone:
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
