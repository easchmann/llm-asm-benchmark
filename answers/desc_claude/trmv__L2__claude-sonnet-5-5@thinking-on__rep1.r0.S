    .text
    .globl trmv
    .type trmv, @function
trmv:
    xorq    %r8, %r8            # i = 0
    movq    %rsi, %r9           # row pointer
.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone
    leaq    1(%r8), %r11        # count = i+1
    xorq    %r10, %r10          # j = 0
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    movq    %r11, %rax
    andq    $-4, %rax           # vector limit (multiple of 4)
    jz      .Ltail
.Lvec:
    vmovupd (%r9,%r10,8), %xmm2
    vmovupd 16(%r9,%r10,8), %xmm3
    vmovupd (%rdx,%r10,8), %xmm4
    vmovupd 16(%rdx,%r10,8), %xmm5
    vmulpd  %xmm4, %xmm2, %xmm2
    vmulpd  %xmm5, %xmm3, %xmm3
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm1, %xmm1
    addq    $4, %r10
    cmpq    %rax, %r10
    jb      .Lvec
.Ltail:
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ltl:
    cmpq    %r11, %r10
    jge     .Lstore
    vmovsd  (%r9,%r10,8), %xmm2
    vmulsd  (%rdx,%r10,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r10
    jmp     .Ltl
.Lstore:
    vmovsd  %xmm0, (%rcx,%r8,8)
    leaq    (%r9,%rdi,8), %r9   # next row
    incq    %r8
    jmp     .Lrow
.Ldone:
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack,"",@progbits
