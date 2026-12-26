    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbx
    movq    16(%rsp), %r10         # y (7th arg, shifted by the push)
    xorl    %r11d, %r11d           # i = 0
.Lrow:
    cmpq    %rdi, %r11
    jge     .Ldone
    movq    (%rdx,%r11,8), %rax    # k = rowptr[i]
    movq    8(%rdx,%r11,8), %rsi   # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0
    cmpq    %rsi, %rax
    jge     .Lstore
.Lnz:
    movq    (%rcx,%rax,8), %rbx    # col[k]
    vmovsd  (%r8,%rax,8), %xmm1    # val[k]
    vmulsd  (%r9,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lnz
.Lstore:
    vmovsd  %xmm0, (%r10,%r11,8)
    incq    %r11
    jmp     .Lrow
.Ldone:
    popq    %rbx
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
