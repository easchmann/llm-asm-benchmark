    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbx
    movq    16(%rsp), %r10       # y
    testq   %rdi, %rdi
    jle     .Ldone
    xorl    %r11d, %r11d         # i = 0
    movq    (%rdx), %rax         # k = rowptr[0]
.Lrow:
    movq    8(%rdx,%r11,8), %rsi # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0
    cmpq    %rsi, %rax
    jge     .Lstore
.Lnz:
    movq    (%rcx,%rax,8), %rbx  # column index
    movsd   (%r8,%rax,8), %xmm1  # val[k]
    mulsd   (%r9,%rbx,8), %xmm1  # * x[col]
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lnz
.Lstore:
    movsd   %xmm0, (%r10,%r11,8)
    incq    %r11
    cmpq    %rdi, %r11
    jl      .Lrow
.Ldone:
    popq    %rbx
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
