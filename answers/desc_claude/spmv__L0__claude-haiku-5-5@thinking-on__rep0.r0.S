# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,              y on stack at 8(%rsp) at entry
#
# Register use:
#   rax = i, r11 = k, rsi = row end, rbx = col index temp,
#   r10 = y, xmm0 = s, xmm1 = temp

        .text
        .globl  spmv
        .type   spmv, @function

spmv:
        pushq   %rbx                    # save callee-saved register
        movq    16(%rsp), %r10          # y (8(%rsp) at entry + 8 for pushed rbx)
        xorl    %eax, %eax              # i = 0

.Lrow:
        cmpq    %rdi, %rax              # if i >= nrows, done
        jge     .Ldone

        movq    (%rdx,%rax,8), %r11     # k   = rowptr[i]
        movq    8(%rdx,%rax,8), %rsi    # end = rowptr[i+1]
        xorpd   %xmm0, %xmm0            # s = 0.0

        cmpq    %rsi, %r11              # empty row?
        jge     .Lstore

.Lnz:
        movq    (%rcx,%r11,8), %rbx     # rbx = col[k]
        movsd   (%r8,%r11,8), %xmm1     # xmm1 = val[k]
        mulsd   (%r9,%rbx,8), %xmm1     # xmm1 = val[k] * x[col[k]]
        addsd   %xmm1, %xmm0            # s += product
        incq    %r11                    # k++
        cmpq    %rsi, %r11
        jl      .Lnz

.Lstore:
        movsd   %xmm0, (%r10,%rax,8)    # y[i] = s
        incq    %rax
        jmp     .Lrow

.Ldone:
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
