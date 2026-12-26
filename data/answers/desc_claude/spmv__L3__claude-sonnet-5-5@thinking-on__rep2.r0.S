    .text
    .globl spmv
    .type spmv, @function
spmv:
    xorq    %r11, %r11             # i = 0
    movq    (%rdx), %rax           # k = rowptr[0]
.Lrow:
    cmpq    %rdi, %r11
    jge     .Ldone
    movq    8(%rdx,%r11,8), %rsi   # end = rowptr[i+1]
    xorpd   %xmm0, %xmm0
    cmpq    %rsi, %rax
    jge     .Lstore
.Lnz:
    movq    (%rcx,%rax,8), %r10    # column index
    movsd   (%r8,%rax,8), %xmm1    # val[k]
    mulsd   (%r9,%r10,8), %xmm1    # * x[col]
    addsd   %xmm1, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lnz
.Lstore:
    movq    8(%rsp), %r10          # y
    movsd   %xmm0, (%r10,%r11,8)
    incq    %r11
    jmp     .Lrow
.Ldone:
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
