    .text
    .globl spmv
    .type spmv, @function
spmv:
    movq    8(%rsp), %r10          # y
.Lrow:
    movq    (%rdx), %rsi           # k = rowptr[i]
    movq    8(%rdx), %r11          # end = rowptr[i+1]
    vxorpd  %xmm0, %xmm0, %xmm0    # s = 0.0
.Linner:
    cmpq    %r11, %rsi
    jge     .Lstore
    movq    (%rcx,%rsi,8), %rax    # col[k]
    vmovsd  (%r8,%rsi,8), %xmm1    # val[k]
    vmulsd  (%r9,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    jmp     .Linner
.Lstore:
    vmovsd  %xmm0, (%r10)
    addq    $8, %r10
    addq    $8, %rdx
    decq    %rdi
    jnz     .Lrow
    ret
    .size spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
