# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 arguments:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,      y is the 7th argument at 8(%rsp) on entry.

        .text
        .globl  spmv
        .type   spmv, @function

spmv:
        movq    8(%rsp), %r10           # r10 = y (7th argument)
        pushq   %rbx                    # rbx is callee-saved; used as scratch
        xorl    %r11d, %r11d            # r11 = i = 0

.Lrow:
        cmpq    %rdi, %r11              # if i >= nrows, done
        jge     .Ldone
        movq    (%rdx,%r11,8), %rax     # k    = rowptr[i]
        movq    8(%rdx,%r11,8), %rsi    # kend = rowptr[i+1]
        xorpd   %xmm0, %xmm0            # sum = 0.0

.Lnz:
        cmpq    %rsi, %rax              # if k >= kend, row finished
        jge     .Lstore
        movq    (%rcx,%rax,8), %rbx     # rbx = col[k]
        movsd   (%r8,%rax,8), %xmm1     # xmm1 = val[k]
        mulsd   (%r9,%rbx,8), %xmm1     # xmm1 = val[k] * x[col[k]]
        addsd   %xmm1, %xmm0            # sum += product
        incq    %rax                    # k++
        jmp     .Lnz

.Lstore:
        movsd   %xmm0, (%r10,%r11,8)    # y[i] = sum
        incq    %r11                    # i++
        jmp     .Lrow

.Ldone:
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
