    .text
    .globl spmv
    .type spmv, @function
spmv:
    movq    8(%rsp), %r10          # r10 = y
    xorq    %rax, %rax             # rax = i
    movq    (%rdx), %r11           # r11 = k = rowptr[0]
.Lrow:
    cmpq    %rdi, %rax
    jge     .Ldone
    movq    8(%rdx,%rax,8), %rsi   # rsi = end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0    # sum = 0
.Linner:
    cmpq    %rsi, %r11
    jge     .Lstore
    # need a scratch register for the column index: use the
    # caller-saved register that is still free, which is none,
    # so load the index through a memory operand instead
    vmovsd  (%r8,%r11,8), %xmm1    # val[k]
    pushq   %rsi                   # free rsi to hold col[k]
    movq    (%rcx,%r11,8), %rsi    # col[k]
    vmulsd  (%r9,%rsi,8), %xmm1, %xmm1
    popq    %rsi                   # restore end
    vaddsd  %xmm1, %xmm0, %xmm0    # sum += val*x
    incq    %r11
    jmp     .Linner
.Lstore:
    vmovsd  %xmm0, (%r10,%rax,8)
    incq    %rax
    jmp     .Lrow
.Ldone:
    ret
    .size spmv, .-spmv
