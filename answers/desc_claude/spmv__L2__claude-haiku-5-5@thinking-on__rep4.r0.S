# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 ABI:
#   rdi = nrows, rsi = ncols, rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,     y on stack (8(%rsp) at entry)
#
# Computes y[i] = sum_{k=rowptr[i]}^{rowptr[i+1]-1} val[k] * x[col[k]]

        .text
        .globl  spmv
        .type   spmv, @function

spmv:
        pushq   %rbx
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # After 5 pushes, the 7th argument (y) is at 8 + 40 = 48(%rsp)
        movq    48(%rsp), %r10          # r10 = y

        xorq    %rax, %rax              # i = 0
        cmpq    %rdi, %rax
        jge     .Ldone                  # nrows <= 0: nothing to do

.Lrow:
        movq    (%rdx,%rax,8), %r11     # k   = rowptr[i]
        movq    8(%rdx,%rax,8), %rbx    # end = rowptr[i+1]
        xorpd   %xmm0, %xmm0            # sum = 0.0
        cmpq    %rbx, %r11
        jge     .Lstore                 # empty row

.Lnz:
        movq    (%rcx,%r11,8), %r12     # j = col[k]
        movsd   (%r8,%r11,8), %xmm1     # v = val[k]
        mulsd   (%r9,%r12,8), %xmm1     # v *= x[j]
        addsd   %xmm1, %xmm0            # sum += v
        incq    %r11
        cmpq    %rbx, %r11
        jl      .Lnz

.Lstore:
        movsd   %xmm0, (%r10,%rax,8)    # y[i] = sum
        incq    %rax
        cmpq    %rdi, %rax
        jl      .Lrow

.Ldone:
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbx
        ret

        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
