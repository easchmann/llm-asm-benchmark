    .text
    .globl spmv
    .type spmv, @function
spmv:
    pushq   %rbx
    movq    16(%rsp), %r10         # r10 = y (shifted by push)
    xorq    %rax, %rax             # i = 0
    movq    (%rdx), %rsi           # k = rowptr[0]
.Lrow:
    cmpq    %rdi, %rax
    jge     .Ldone
    movq    8(%rdx,%rax,8), %r11   # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0           # sum = 0
.Linner:
    cmpq    %r11, %rsi
    jge     .Lstore
    movq    (%rcx,%rsi,8), %rbx    # col[k]
    movsd   (%r8,%rsi,8), %xmm1    # val[k]
    mulsd   (%r9,%rbx,8), %xmm1    # * x[col[k]]
    addsd   %xmm1, %xmm0
    incq    %rsi
    jmp     .Linner
.Lstore:
    movsd   %xmm0, (%r10,%rax,8)
    incq    %rax
    jmp     .Lrow
.Ldone:
    popq    %rbx
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
