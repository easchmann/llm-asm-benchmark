    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorl    %r8d, %r8d              # i = 0
    movq    %rsi, %r9               # row pointer
    leaq    (,%rdi,8), %r10         # row stride in bytes
.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone
    leaq    1(%r8), %r11            # len = i+1
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm1, %xmm1, %xmm1
    xorl    %eax, %eax              # j = 0
    leaq    -3(%r11), %rsi          # len-3 limit (rsi is free after r9 copy)
.Lvec:
    cmpq    %rsi, %rax
    jge     .Ltail
    vmovupd (%r9,%rax,8), %ymm2
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lvec
.Ltail:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ltl:
    cmpq    %r11, %rax
    jge     .Lstore
    vmovsd  (%r9,%rax,8), %xmm2
    vmulsd  (%rdx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltl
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
