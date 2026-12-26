    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    vmovapd %xmm0, %xmm14        # alpha
    vmovapd %xmm1, %xmm15        # beta
    xorq    %r10, %r10           # i = 0
    movq    %rdi, %rax
    andq    $-4, %rax            # vector limit
.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    xorq    %r11, %r11           # j = 0
.Lvec:
    cmpq    %rax, %r11
    jge     .Lreduce
    vmovupd (%r8,%r11,8), %ymm2
    vmulpd  (%rsi,%r11,8), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    addq    $4, %r11
    jmp     .Lvec
.Lreduce:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
.Ltail:
    cmpq    %rdi, %r11
    jge     .Ldone
    vmovsd  (%r8,%r11,8), %xmm2
    vmulsd  (%rsi,%r11,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  (%rdx,%r11,8), %xmm2, %xmm4
    vaddsd  %xmm4, %xmm1, %xmm1
    incq    %r11
    jmp     .Ltail
.Ldone:
    vmovsd  %xmm0, (%rcx,%r10,8)
    vmulsd  %xmm14, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%r10,8)
    leaq    (,%rdi,8), %r11
    addq    %r11, %rsi
    addq    %r11, %rdx
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow
    vzeroupper
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
