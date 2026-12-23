    .text
    .globl gemver
    .type gemver, @function
gemver:
    # rdi=n xmm0=alpha xmm1=beta rsi=A rdx=u1 rcx=v1 r8=u2 r9=v2
    # stack: 8(%rsp)=w 16=x 24=y 32=z
    movq    %rsi, %rax              # A base
    xorl    %r10d, %r10d
.L1i:
    movsd   (%rdx,%r10,8), %xmm2
    movsd   (%r8,%r10,8), %xmm3
    xorl    %r11d, %r11d
.L1j:
    movsd   (%rcx,%r11,8), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r9,%r11,8), %xmm5
    mulsd   %xmm3, %xmm5
    movsd   (%rsi), %xmm6
    addsd   %xmm4, %xmm6
    addsd   %xmm5, %xmm6
    movsd   %xmm6, (%rsi)
    addq    $8, %rsi
    incq    %r11
    cmpq    %rdi, %r11
    jl      .L1j
    incq    %r10
    cmpq    %rdi, %r10
    jl      .L1i
    movq    %rax, %rsi              # restore A base
    movq    8(%rsp), %rdx           # w
    movq    16(%rsp), %rcx          # x
    movq    24(%rsp), %r8           # y
    movq    32(%rsp), %r9           # z
    pushq   %rbx
    leaq    0(,%rdi,8), %rbx        # row stride in bytes
    xorl    %r10d, %r10d
.L2i:
    movsd   (%rcx,%r10,8), %xmm2
    leaq    (%rsi,%r10,8), %rax
    xorl    %r11d, %r11d
.L2j:
    movsd   (%rax), %xmm3
    mulsd   %xmm1, %xmm3
    mulsd   (%r8,%r11,8), %xmm3
    addsd   %xmm3, %xmm2
    addq    %rbx, %rax
    incq    %r11
    cmpq    %rdi, %r11
    jl      .L2j
    addsd   (%r9,%r10,8), %xmm2
    movsd   %xmm2, (%rcx,%r10,8)
    incq    %r10
    cmpq    %rdi, %r10
    jl      .L2i

    movq    %rsi, %rax
    xorl    %r10d, %r10d
.L3i:
    movsd   (%rdx,%r10,8), %xmm2
    xorl    %r11d, %r11d
.L3j:
    movsd   (%rax,%r11,8), %xmm3
    mulsd   %xmm0, %xmm3
    mulsd   (%rcx,%r11,8), %xmm3
    addsd   %xmm3, %xmm2
    incq    %r11
    cmpq    %rdi, %r11
    jl      .L3j
    movsd   %xmm2, (%rdx,%r10,8)
    addq    %rbx, %rax
    incq    %r10
    cmpq    %rdi, %r10
    jl      .L3i
    popq    %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
