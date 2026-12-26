    .text
    .globl spmv
    .type spmv, @function
spmv:
    movq    8(%rsp), %r10          # y
    movq    (%rdx), %rax           # k = rowptr[0]
    addq    $8, %rdx               # rdx -> rowptr[1]
.Lrow:
    testq   %rdi, %rdi
    jle     .Ldone
    movq    (%rdx), %rsi           # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0    # sum = 0
.Linner:
    cmpq    %rsi, %rax
    jge     .Lstore
    movq    (%rcx,%rax,8), %r11    # column index
    vmovsd  (%r8,%rax,8), %xmm1    # val[k]
    vmulsd  (%r9,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Linner
.Lstore:
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    addq    $8, %rdx
    decq    %rdi
    jmp     .Lrow
.Ldone:
    ret
    .size spmv, .-spmv
