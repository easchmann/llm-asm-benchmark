    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    testq   %rdi, %rdi
    jz      .Lend
    vbroadcastsd %xmm1, %ymm5
.Li:
    movq    %rsi, %rax
    andq    $-4, %rax
    xorl    %r11d, %r11d
.Lsc4:
    cmpq    %rax, %r11
    jae     .Lsc1
    vmulpd  (%rcx,%r11,8), %ymm5, %ymm2
    vmovupd %ymm2, (%rcx,%r11,8)
    addq    $4, %r11
    jmp     .Lsc4
.Lsc1:
    cmpq    %rsi, %r11
    jae     .Lscd
    vmulsd  (%rcx,%r11,8), %xmm5, %xmm2
    vmovsd  %xmm2, (%rcx,%r11,8)
    incq    %r11
    jmp     .Lsc1
.Lscd:
    movq    %r9, %r10
    xorl    %ebx, %ebx
.Lk:
    cmpq    %rdx, %rbx
    jae     .Lkd
    vmulsd  (%r8,%rbx,8), %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm3
    xorl    %r11d, %r11d
.Lj4:
    cmpq    %rax, %r11
    jae     .Lj1
    vmulpd  (%r10,%r11,8), %ymm3, %ymm2
    vaddpd  (%rcx,%r11,8), %ymm2, %ymm2
    vmovupd %ymm2, (%rcx,%r11,8)
    addq    $4, %r11
    jmp     .Lj4
.Lj1:
    cmpq    %rsi, %r11
    jae     .Ljd
    vmulsd  (%r10,%r11,8), %xmm3, %xmm2
    vaddsd  (%rcx,%r11,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%rcx,%r11,8)
    incq    %r11
    jmp     .Lj1
.Ljd:
    leaq    (%r10,%rsi,8), %r10
    incq    %rbx
    jmp     .Lk
.Lkd:
    leaq    (%r8,%rdx,8), %r8
    leaq    (%rcx,%rsi,8), %rcx
    decq    %rdi
    jnz     .Li
.Lend:
    vzeroupper
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
