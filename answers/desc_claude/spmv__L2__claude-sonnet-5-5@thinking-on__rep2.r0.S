.text
.globl spmv
.type spmv, @function
spmv:
    movq    8(%rsp), %r10          # y
    testq   %rdi, %rdi
    jle     .Ldone
    xorq    %rax, %rax             # i = 0
.Lrow:
    movq    (%rdx,%rax,8), %r11    # j = rowptr[i]
    xorpd   %xmm0, %xmm0
    cmpq    8(%rdx,%rax,8), %r11   # j vs end
    jge     .Lstore
.Lnz:
    movq    (%rcx,%r11,8), %rsi    # column index
    movsd   (%r8,%r11,8), %xmm1    # val[j]
    mulsd   (%r9,%rsi,8), %xmm1    # * x[col]
    addsd   %xmm1, %xmm0
    incq    %r11
    cmpq    8(%rdx,%rax,8), %r11
    jl      .Lnz
.Lstore:
    movsd   %xmm0, (%r10,%rax,8)
    incq    %rax
    cmpq    %rdi, %rax
    jl      .Lrow
.Ldone:
    ret
.size spmv, .-spmv
