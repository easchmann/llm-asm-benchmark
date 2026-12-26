    .text
    .globl  spmv
    .type   spmv, @function
spmv:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    movq    32(%rsp), %r10          /* y */
    testq   %rdi, %rdi
    jle     2f
    xorq    %r11, %r11
    movq    (%rdx), %rbx
1:  movq    8(%rdx,%r11,8), %r12
    vxorpd  %xmm0, %xmm0, %xmm0
    cmpq    %r12, %rbx
    jge     3f
4:  movq    (%rcx,%rbx,8), %rax
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  (%r8,%rbx,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $1, %rbx
    cmpq    %r12, %rbx
    jl      4b
3:  vmovsd  %xmm0, (%r10,%r11,8)
    movq    %r12, %rbx
    addq    $1, %r11
    cmpq    %rdi, %r11
    jl      1b
2:  popq    %r13
    popq    %r12
    popq    %rbx
    ret
    .size   spmv, .-spmv
    .section .note.GNU-stack,"",@progbits
