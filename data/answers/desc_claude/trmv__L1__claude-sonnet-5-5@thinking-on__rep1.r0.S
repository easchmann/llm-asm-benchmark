    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorl    %r8d, %r8d              # i = 0
    movq    %rsi, %r9               # row pointer
.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone
    leaq    1(%r8), %r11            # count = i+1
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1     # scalar accumulator in xmm1
    xorl    %r10d, %r10d            # j = 0
    movq    %r11, %rax
    andq    $-4, %rax               # vector limit
    testq   %rax, %rax
    jz      .Ltail
.Lvec:
    vmovupd (%r9,%r10,8), %ymm2
    vmovupd (%rdx,%r10,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %r10
    cmpq    %rax, %r10
    jl      .Lvec
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ltail:
    cmpq    %r11, %r10
    jge     .Lstore
    vmovsd  (%r9,%r10,8), %xmm2
    vmulsd  (%rdx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r10
    jmp     .Ltail
.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    leaq    (%r9,%rdi,8), %r9       # next row
    incq    %r8
    jmp     .Lrow
.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
