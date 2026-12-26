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
    xorl    %eax, %eax              # i = 0
    movq    (%rdx), %r11            # k = rowptr[0]

.Lrow:
    movq    8(%rdx,%rax,8), %rsi    # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0            # s = 0.0
    cmpq    %rsi, %r11
    jge     .Lstore

    # handle odd count first so remaining count is even
    movq    %rsi, %rbx
    subq    %r11, %rbx
    testq   $1, %rbx
    jz      .Lpair

    movq    (%rcx,%r11,8), %rbx
    movsd   (%r8,%r11,8), %xmm1
    mulsd   (%r9,%rbx,8), %xmm1
    addsd   %xmm1, %xmm0
    incq    %r11
    cmpq    %rsi, %r11
    jge     .Lstore

.Lpair:
    movq    (%rcx,%r11,8), %rbx
    movsd   (%r8,%r11,8), %xmm1
    mulsd   (%r9,%rbx,8), %xmm1
    movq    8(%rcx,%r11,8), %rbx
    movsd   8(%r8,%r11,8), %xmm2
    mulsd   (%r9,%rbx,8), %xmm2
    addsd   %xmm1, %xmm0
    addsd   %xmm2, %xmm0
    addq    $2, %r11
    cmpq    %rsi, %r11
    jl      .Lpair

.Lstore:
    movq    %rsi, %r11              # k = rowptr[i+1] (handles empty rows)
    movsd   %xmm0, (%r10,%rax,8)    # y[i] = s
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow

    popq    %rbx
    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
