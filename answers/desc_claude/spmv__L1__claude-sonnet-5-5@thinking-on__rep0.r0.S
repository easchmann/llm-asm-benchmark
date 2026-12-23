    .text
    .globl spmv
    .type spmv, @function
spmv:
    xorq    %r11, %r11             # i = 0
    testq   %rdi, %rdi
    jle     .Ldone
.Lrow:
    movq    (%rdx,%r11,8), %rax    # k = rowptr[i]
    movq    8(%rdx,%r11,8), %rsi   # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0
    cmpq    %rsi, %rax
    jge     .Lstore
.Linner:
    movq    (%rcx,%rax,8), %r10    # col[k]
    vmovsd  (%r8,%rax,8), %xmm1    # val[k]
    vmulsd  (%r9,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Linner
.Lstore:
    movq    8(%rsp), %r10          # y
    vmovsd  %xmm0, (%r10,%r11,8)
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow
.Ldone:
    ret
    .size spmv, .-spmv
