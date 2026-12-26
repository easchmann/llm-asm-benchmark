    .text
    .globl spmv
    .type spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
# r8 = val, r9 = x, 8(%rsp) = y
spmv:
    pushq   %rbx
    movq    16(%rsp), %r10          # y
    xorl    %r11d, %r11d            # i = 0
    movq    (%rdx), %rax            # k = rowptr[0]

.Lrow:
    movq    8(%rdx,%r11,8), %rsi    # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0.0

    movq    %rsi, %rbx
    subq    %rax, %rbx              # remaining = end - k
    cmpq    $4, %rbx
    jl      .Ltail

.Lunroll:
    movq    (%rcx,%rax,8), %rbx
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    movq    8(%rcx,%rax,8), %rbx
    vmovsd  8(%r8,%rax,8), %xmm2
    vmulsd  (%r9,%rbx,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    movq    16(%rcx,%rax,8), %rbx
    vmovsd  16(%r8,%rax,8), %xmm3
    vmulsd  (%r9,%rbx,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0

    movq    24(%rcx,%rax,8), %rbx
    vmovsd  24(%r8,%rax,8), %xmm4
    vmulsd  (%r9,%rbx,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0

    addq    $4, %rax
    leaq    4(%rax), %rbx
    cmpq    %rsi, %rbx
    jle     .Lunroll

.Ltail:
    cmpq    %rsi, %rax
    jge     .Lstore
.Lone:
    movq    (%rcx,%rax,8), %rbx
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lone

.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)    # y[i] = sum
    movq    %rsi, %rax              # k = end
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    popq    %rbx
    vzeroupper
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
