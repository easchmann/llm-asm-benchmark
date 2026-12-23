    .text
    .globl  spmv
    .type   spmv, @function
# void spmv(long nrows, long ncols, const long *rowptr, const long *col,
#           const double *val, const double *x, double *y)
# rdi = nrows, rsi = ncols (unused), rdx = rowptr, rcx = col,
# r8 = val, r9 = x, 8(%rsp) = y
spmv:
    movq    8(%rsp), %r10           # y
    pushq   %rbx
    pushq   %r12

    xorl    %eax, %eax              # i = 0
    movq    (%rdx), %r11            # k = rowptr[0]

.Lrow:
    movq    8(%rdx,%rax,8), %rsi    # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0     # s = 0.0

    # main loop: two nonzeros per iteration, additions kept in order
    leaq    -1(%rsi), %r12          # need k+1 < end  <=>  k < end-1
    cmpq    %r12, %r11
    jge     .Ltail
.Lpair:
    movq    (%rcx,%r11,8), %rbx
    vmovsd  (%r8,%r11,8), %xmm1
    vmulsd  (%r9,%rbx,8), %xmm1, %xmm1
    movq    8(%rcx,%r11,8), %rbx
    vmovsd  8(%r8,%r11,8), %xmm2
    vmulsd  (%r9,%rbx,8), %xmm2, %xmm2
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    addq    $2, %r11
    cmpq    %r12, %r11
    jl      .Lpair

.Ltail:
    cmpq    %rsi, %r11
    jge     .Lstore
    movq    (%rcx,%r11,8), %rbx
    vmovsd  (%r8,%r11,8), %xmm1
    vmulsd  (%r9,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lstore:
    vmovsd  %xmm0, (%r10,%rax,8)    # y[i] = s
    movq    %rsi, %r11              # k = rowptr[i+1]
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow

    popq    %r12
    popq    %rbx
    vzeroupper
    ret
    .size   spmv, .-spmv

    .section .note.GNU-stack,"",@progbits
