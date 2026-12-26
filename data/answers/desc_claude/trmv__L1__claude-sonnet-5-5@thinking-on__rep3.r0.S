    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorl    %r8d, %r8d              # i = 0
    movq    %rsi, %r9               # row pointer
    movq    %rdi, %r10
    shlq    $3, %r10                # row stride in bytes
.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone
    leaq    1(%r8), %r11            # count = i+1
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %eax, %eax              # j = 0
    movq    %r11, %rsi
    andq    $-4, %rsi               # vector limit
.Lvec:
    cmpq    %rsi, %rax
    jge     .Lvecend
    vmovupd (%r9,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lvec
.Lvecend:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ltail:
    cmpq    %r11, %rax
    jge     .Lstore
    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  (%rdx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail
.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    addq    %r10, %r9
    incq    %r8
    jmp     .Lrow
.Ldone:
    vzeroupper
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
