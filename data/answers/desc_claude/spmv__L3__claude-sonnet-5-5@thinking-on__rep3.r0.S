.text
.globl spmv
.type spmv, @function
spmv:
    pushq   %rbx
    movq    16(%rsp), %rax         # rax = y (8 for the push, 8 for the return address)
    testq   %rdi, %rdi
    jle     .Ldone
    xorq    %r10, %r10             # r10 = i
    movq    (%rdx), %r11           # r11 = k
.Lrow:
    movq    8(%rdx,%r10,8), %rsi   # rsi = end = rowptr[i+1]
    xorpd   %xmm0, %xmm0
    cmpq    %rsi, %r11
    jge     .Lstore
.Lnz:
    movq    (%rcx,%r11,8), %rbx    # rbx = col[k]
    movsd   (%r8,%r11,8), %xmm1    # xmm1 = val[k]
    mulsd   (%r9,%rbx,8), %xmm1    # xmm1 *= x[col[k]]
    addsd   %xmm1, %xmm0
    incq    %r11
    cmpq    %rsi, %r11
    jl      .Lnz
.Lstore:
    movsd   %xmm0, (%rax,%r10,8)   # y[i] = sum
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow
.Ldone:
    popq    %rbx
    ret
.size spmv, .-spmv
