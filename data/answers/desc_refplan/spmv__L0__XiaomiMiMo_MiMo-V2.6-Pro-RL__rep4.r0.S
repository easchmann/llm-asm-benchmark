#
# void spmv(long nrows, long ncols, const long *rowptr,
#           const long *col, const double *val,
#           const double *x, double *y);
#
# System V AMD64: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col,
#                 r8=val, r9=x, 8(%rsp)=y  (7th argument, stack).
#
# Register usage (all caller-saved, nothing is pushed, rsp untouched):
#   rdi  = remaining row count
#   rdx  = &rowptr[i]        (advances by 8 per row)
#   r10  = &y[i]             (advances by 8 per row)
#   rax  = k                 (current nonzero position)
#   rsi  = rowptr[i+1]       (end position; ncols is not needed any more)
#   r11  = col[k]
#   xmm0 = row sum s,  xmm1 = temporary
#   rcx = col, r8 = val, r9 = x stay fixed.
#

        .text
        .p2align 4
        .globl  spmv
        .type   spmv, @function
spmv:
        movq    8(%rsp), %r10           # r10 = y
        testq   %rdi, %rdi              # nrows <= 0 ?
        jle     .Ldone

        .p2align 4
.Lrow:
        movq    (%rdx), %rax            # k   = rowptr[i]
        movq    8(%rdx), %rsi           # end = rowptr[i+1]  (always valid)
        vxorpd  %xmm0, %xmm0, %xmm0     # s = 0.0

        .p2align 4
.Linner:
        cmpq    %rsi, %rax              # k >= end ?
        jge     .Lrowend
        movq    (%rcx,%rax,8), %r11     # r11 = col[k]
        vmovsd  (%r8,%rax,8), %xmm1     # xmm1 = val[k]
        vmulsd  (%r9,%r11,8), %xmm1, %xmm1   # val[k] * x[col[k]]
        vaddsd  %xmm1, %xmm0, %xmm0     # s += val[k] * x[col[k]]  (in k order)
        incq    %rax                    # k++
        jmp     .Linner

.Lrowend:
        vmovsd  %xmm0, (%r10)           # y[i] = s   (always written)
        addq    $8, %rdx                # &rowptr[i+1]
        addq    $8, %r10                # &y[i+1]
        decq    %rdi
        jg      .Lrow

.Ldone:
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
