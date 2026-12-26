    .text
    .globl  spmv
    .type   spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
# r8 = val, r9 = x, 8(%rsp) = y
spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    movq    32(%rsp), %r10          # y (after 3 pushes)
    xorl    %r11d, %r11d            # i = 0
    movq    (%rdx), %rax            # k = rowptr[0]

.Lrow:
    movq    8(%rdx,%r11,8), %rsi    # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0     # s = 0.0

.Lloop4:
    leaq    4(%rax), %rbx
    cmpq    %rsi, %rbx
    jg      .Lloop1

    movq    (%rcx,%rax,8), %r12
    movq    8(%rcx,%rax,8), %r13
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%r12,8), %xmm1, %xmm1
    vmovsd  8(%r8,%rax,8), %xmm2
    vmulsd  (%r9,%r13,8), %xmm2, %xmm2
    movq    16(%rcx,%rax,8), %r12
    movq    24(%rcx,%rax,8), %r13
    vmovsd  16(%r8,%rax,8), %xmm3
    vmulsd  (%r9,%r12,8), %xmm3, %xmm3
    vmovsd  24(%r8,%rax,8), %xmm4
    vmulsd  (%r9,%r13,8), %xmm4, %xmm4

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    movq    %rbx, %rax
    jmp     .Lloop4

.Lloop1:
    cmpq    %rsi, %rax
    jge     .Lstore
    movq    (%rcx,%rax,8), %r12
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%r12,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Lloop1

.Lstore:
    movq    %rsi, %rax              # k = rowptr[i+1]
    vmovsd  %xmm0, (%r10,%r11,8)    # y[i] = s
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    popq    %r13
    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
