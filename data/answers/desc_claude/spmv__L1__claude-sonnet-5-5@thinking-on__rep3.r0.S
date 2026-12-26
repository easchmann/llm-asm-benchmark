    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbx
    movq    16(%rsp), %r10         # y (7th arg, shifted by the push)
    xorq    %rax, %rax             # i = 0
    testq   %rdi, %rdi
    jle     .Ldone
.Lrow:
    movq    (%rdx,%rax,8), %r11    # k = rowptr[i]
    movq    8(%rdx,%rax,8), %rsi   # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0    # sum = 0
    cmpq    %rsi, %r11
    jge     .Lstore
.Lnz:
    movq    (%rcx,%r11,8), %rbx    # col[k]
    vmovsd  (%r8,%r11,8), %xmm1    # val[k]
    vmulsd  (%r9,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    cmpq    %rsi, %r11
    jl      .Lnz
.Lstore:
    vmovsd  %xmm0, (%r10,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow
.Ldone:
    popq    %rbx
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
