    .text
    .globl bicg
    .type bicg, @function
bicg:
    movq    8(%rsp), %rax            # r pointer
    pushq   %rbx
    leaq    -3(%rdi), %rbx           # m-3 for the vector loop limit
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r10, %r10
1:
    cmpq    %rdi, %r10
    jge     2f
    vmovsd  %xmm0, (%rcx,%r10,8)
    incq    %r10
    jmp     1b
2:
    xorq    %r10, %r10
.Louter:
    cmpq    %rsi, %r10
    jge     .Ldone
    vbroadcastsd (%rax,%r10,8), %ymm1
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r11, %r11
.Lvec:
    cmpq    %rbx, %r11
    jge     .Lvecend
    vmovupd (%rdx,%r11,8), %ymm2
    vmulpd  (%r9,%r11,8), %ymm2, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    vmulpd  %ymm1, %ymm2, %ymm4
    vaddpd  (%rcx,%r11,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r11,8)
    addq    $4, %r11
    jmp     .Lvec
.Lvecend:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ltail:
    cmpq    %rdi, %r11
    jge     .Ltailend
    vmovsd  (%rdx,%r11,8), %xmm2
    vmulsd  (%r9,%r11,8), %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    vmulsd  %xmm1, %xmm2, %xmm4
    vaddsd  (%rcx,%r11,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%r11,8)
    incq    %r11
    jmp     .Ltail
.Ltailend:
    vmovsd  %xmm0, (%r8,%r10,8)
    leaq    (%rdx,%rdi,8), %rdx
    incq    %r10
    jmp     .Louter
.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
