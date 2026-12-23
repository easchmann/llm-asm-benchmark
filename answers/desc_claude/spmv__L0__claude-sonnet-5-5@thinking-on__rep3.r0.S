    .text
    .globl spmv
    .type spmv, @function
spmv:
    movq    8(%rsp), %r10          # y
    xorq    %r11, %r11             # i = 0
.Louter:
    cmpq    %rdi, %r11
    jge     .Ldone
    movq    (%rdx,%r11,8), %rax    # k = rowptr[i]
    xorpd   %xmm0, %xmm0           # s = 0.0
    cmpq    8(%rdx,%r11,8), %rax   # k >= rowptr[i+1]?
    jge     .Lstore
.Linner:
    movq    (%rcx,%rax,8), %rsi    # col[k]
    movsd   (%r8,%rax,8), %xmm1    # val[k]
    mulsd   (%r9,%rsi,8), %xmm1    # * x[col[k]]
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    8(%rdx,%r11,8), %rax
    jl      .Linner
.Lstore:
    movsd   %xmm0, (%r10,%r11,8)
    incq    %r11
    jmp     .Louter
.Ldone:
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
