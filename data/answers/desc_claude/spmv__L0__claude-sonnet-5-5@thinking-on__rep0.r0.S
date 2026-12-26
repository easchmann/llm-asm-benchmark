    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbx
    movq    16(%rsp), %r10          # y
    xorq    %rax, %rax              # i = 0
    movq    (%rdx), %r11            # k = rowptr[0]
.Lrow:
    movq    8(%rdx,%rax,8), %rbx    # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0     # s = 0
    cmpq    %rbx, %r11
    jge     .Lstore
.Linner:
    movq    (%rcx,%r11,8), %rsi     # col[k]
    vmovsd  (%r8,%r11,8), %xmm1     # val[k]
    vmulsd  (%r9,%rsi,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    cmpq    %rbx, %r11
    jl      .Linner
.Lstore:
    vmovsd  %xmm0, (%r10,%rax,8)
    movq    %rbx, %r11              # k = end (keeps k consistent for next row)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow
    popq    %rbx
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
