# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
#
# System V AMD64 args:
#   rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
#   r8  = val,   r9  = x,      y on stack (7th argument)

    .text
    .globl spmv
    .type  spmv, @function

spmv:
    push    %rbx
    push    %r12
    movq    24(%rsp), %r10          # y (return addr at 16(%rsp) after two pushes)

    xorl    %r11d, %r11d            # i = 0
    testq   %rdi, %rdi
    jle     .Ldone                  # nrows <= 0: nothing to do

.Lrow:
    movq    (%rdx,%r11,8), %rax     # k    = rowptr[i]
    movq    8(%rdx,%r11,8), %r12    # kend = rowptr[i+1]
    xorpd   %xmm0, %xmm0            # s = 0.0
    cmpq    %r12, %rax
    jge     .Lstore                 # empty row

.Lnz:
    movq    (%rcx,%rax,8), %rbx     # c = col[k]
    movsd   (%r8,%rax,8), %xmm1     # val[k]
    mulsd   (%r9,%rbx,8), %xmm1     # val[k] * x[c]
    addsd   %xmm1, %xmm0            # s += product
    incq    %rax
    cmpq    %r12, %rax
    jl      .Lnz

.Lstore:
    movsd   %xmm0, (%r10,%r11,8)    # y[i] = s
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

.Ldone:
    pop     %r12
    pop     %rbx
    ret

    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
