    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbx
    movq    16(%rsp), %rax         # y (stack arg, shifted by the push)
    xorq    %r10, %r10             # i = 0
    movq    (%rdx), %r11           # k = rowptr[0]
.Lrow:
    cmpq    %rdi, %r10
    jge     .Ldone
    movq    8(%rdx,%r10,8), %rsi   # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0           # s = 0
.Linner:
    cmpq    %rsi, %r11
    jge     .Lstore
    movq    (%rcx,%r11,8), %rbx    # col[k]
    movsd   (%r8,%r11,8), %xmm1    # val[k]
    mulsd   (%r9,%rbx,8), %xmm1    # * x[col[k]]
    addsd   %xmm1, %xmm0           # s += ...
    incq    %r11
    jmp     .Linner
.Lstore:
    movsd   %xmm0, (%rax,%r10,8)   # y[i] = s
    incq    %r10
    jmp     .Lrow
.Ldone:
    popq    %rbx
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
