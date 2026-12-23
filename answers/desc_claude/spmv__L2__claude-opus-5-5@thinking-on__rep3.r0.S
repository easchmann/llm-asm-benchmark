# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V arguments:
#   rdi = nrows
#   rsi = ncols (not needed)
#   rdx = rowptr
#   rcx = col
#   r8  = val
#   r9  = x
#   8(%rsp) = y  (7th argument, on the stack)

        .text
        .globl  spmv
        .type   spmv, @function
spmv:
        pushq   %rbx                    # rbx is callee-saved
        movq    16(%rsp), %r10          # r10 = y (offset +8 because of the push)

        xorq    %r11, %r11              # r11 = i = 0
        movq    (%rdx), %rax            # rax = k = rowptr[0]

.Lrow:
        movq    8(%rdx,%r11,8), %rsi    # rsi = end = rowptr[i+1]
        xorpd   %xmm0, %xmm0            # sum = 0.0
        cmpq    %rsi, %rax
        jge     .Lstore                 # empty row

.Linner:
        movq    (%rcx,%rax,8), %rbx     # j = col[k]
        movsd   (%r8,%rax,8), %xmm1     # val[k]
        mulsd   (%r9,%rbx,8), %xmm1     # val[k] * x[j]
        addsd   %xmm1, %xmm0            # sum += ...
        incq    %rax
        cmpq    %rsi, %rax
        jl      .Linner

.Lstore:
        movsd   %xmm0, (%r10,%r11,8)    # y[i] = sum
        movq    %rsi, %rax              # k = rowptr[i+1] (next row's start)
        incq    %r11
        cmpq    %rdi, %r11
        jl      .Lrow

        popq    %rbx
        ret
        .size   spmv, .-spmv

        .section .note.GNU-stack,"",@progbits
