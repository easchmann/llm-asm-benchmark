    .text
    .globl bicg
    .type bicg, @function
bicg:
    movq    8(%rsp), %r10            # r pointer
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax
1:
    leaq    4(%rax), %r11
    cmpq    %rdi, %r11
    ja      2f
    vmovupd %ymm2, (%rcx,%rax,8)
    movq    %r11, %rax
    jmp     1b
2:
    cmpq    %rdi, %rax
    jae     3f
    vmovsd  %xmm2, (%rcx,%rax,8)
    incq    %rax
    jmp     2b
3:
    testq   %rsi, %rsi
    jle     9f
Li:
    vbroadcastsd (%r10), %ymm0
    addq    $8, %r10
    vxorpd  %ymm1, %ymm1, %ymm1
    xorl    %eax, %eax
Lv:
    leaq    4(%rax), %r11
    cmpq    %rdi, %r11
    ja      Lred
    vmovupd (%rdx,%rax,8), %ymm3
    vmulpd  %ymm0, %ymm3, %ymm4
    vaddpd  (%rcx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%rax,8)
    vmulpd  (%r9,%rax,8), %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    movq    %r11, %rax
    jmp     Lv
Lred:
    vextractf128 $1, %ymm1, %xmm3
    vaddpd  %xmm3, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1
Lt:
    cmpq    %rdi, %rax
    jae     Ldone
    vmovsd  (%rdx,%rax,8), %xmm3
    vmulsd  %xmm0, %xmm3, %xmm4
    vaddsd  (%rcx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%rax,8)
    vmulsd  (%r9,%rax,8), %xmm3, %xmm3
    vaddsd  %xmm3, %xmm1, %xmm1
    incq    %rax
    jmp     Lt
Ldone:
    vmovsd  %xmm1, (%r8)
    addq    $8, %r8
    leaq    (%rdx,%rdi,8), %rdx
    decq    %rsi
    jnz     Li
9:
    vzeroupper
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
