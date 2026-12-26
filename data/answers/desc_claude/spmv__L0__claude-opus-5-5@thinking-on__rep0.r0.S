    .text
    .globl  spmv
    .type   spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
# r8 = val, r9 = x, 8(%rsp) = y
spmv:
    pushq   %rbx
    movq    16(%rsp), %r10          # y
    xorl    %r11d, %r11d            # i = 0
    testq   %rdi, %rdi
    jle     .Ldone

.Lrow:
    movq    (%rdx,%r11,8), %rax     # k   = rowptr[i]
    movq    8(%rdx,%r11,8), %rsi    # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0            # s = 0.0
    cmpq    %rsi, %rax
    jge     .Lstore

    # handle pairs while k+1 < end
    leaq    1(%rax), %rbx
    cmpq    %rsi, %rbx
    jge     .Ltail
.Lpair:
    movq    (%rcx,%rax,8), %rbx
    movsd   (%r8,%rax,8), %xmm1
    mulsd   (%r9,%rbx,8), %xmm1
    movq    8(%rcx,%rax,8), %rbx
    movsd   8(%r8,%rax,8), %xmm2
    mulsd   (%r9,%rbx,8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addq    $2, %rax
    leaq    1(%rax), %rbx
    cmpq    %rsi, %rbx
    jl      .Lpair

.Ltail:
    cmpq    %rsi, %rax
    jge     .Lstore
    movq    (%rcx,%rax,8), %rbx
    movsd   (%r8,%rax,8), %xmm1
    mulsd   (%r9,%rbx,8), %xmm1
    addsd   %xmm1, %xmm0

.Lstore:
    movsd   %xmm0, (%r10,%r11,8)    # y[i] = s
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

.Ldone:
    popq    %rbx
    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
