    .text
    .globl spmv
    .type spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
# r8 = val, r9 = x, 8(%rsp) = y
spmv:
    pushq   %rbx
    pushq   %r12
    movq    24(%rsp), %r10          # y (7th arg; 8 ret + 16 pushes)
    xorq    %r11, %r11              # i = 0
    movq    (%rdx), %rax            # k = rowptr[0]

.Lrow:
    movq    8(%rdx,%r11,8), %rsi    # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0     # sum = 0

.Lpair:
    leaq    1(%rax), %rbx
    cmpq    %rsi, %rbx
    jge     .Ltail
    movq    (%rcx,%rax,8), %rbx
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    movq    8(%rcx,%rax,8), %r12
    vmovsd  8(%r8,%rax,8), %xmm2
    vmulsd  (%r9,%r12,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $2, %rax
    jmp     .Lpair

.Ltail:
    cmpq    %rsi, %rax
    jge     .Lstore
    movq    (%rcx,%rax,8), %rbx
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax

.Lstore:
    movq    %rsi, %rax              # k = end (next row start)
    vmovsd  %xmm0, (%r10,%r11,8)
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow

    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
