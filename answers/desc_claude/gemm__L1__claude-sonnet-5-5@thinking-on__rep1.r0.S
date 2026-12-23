    .text
    .globl gemm
    .type gemm, @function
gemm:
    push    %rbx
    vbroadcastsd %xmm0, %ymm3
    vbroadcastsd %xmm1, %ymm2
.Li:
    xorl    %eax, %eax
.Lsv:
    leaq    4(%rax), %rbx
    cmpq    %rsi, %rbx
    ja      .Lst
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)
    movq    %rbx, %rax
    jmp     .Lsv
.Lst:
    cmpq    %rsi, %rax
    jae     .Lsdone
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lst
.Lsdone:
    movq    %r9, %r10
    movq    %rdx, %r11
.Lk:
    vmovsd  (%r8), %xmm4
    vmulsd  %xmm0, %xmm4, %xmm4
    vbroadcastsd %xmm4, %ymm4
    addq    $8, %r8
    xorl    %eax, %eax
.Ljv:
    leaq    4(%rax), %rbx
    cmpq    %rsi, %rbx
    ja      .Ljt
    vmulpd  (%r10,%rax,8), %ymm4, %ymm5
    vaddpd  (%rcx,%rax,8), %ymm5, %ymm5
    vmovupd %ymm5, (%rcx,%rax,8)
    movq    %rbx, %rax
    jmp     .Ljv
.Ljt:
    cmpq    %rsi, %rax
    jae     .Ljdone
    vmulsd  (%r10,%rax,8), %xmm4, %xmm5
    vaddsd  (%rcx,%rax,8), %xmm5, %xmm5
    vmovsd  %xmm5, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ljt
.Ljdone:
    leaq    (%r10,%rsi,8), %r10
    decq    %r11
    jnz     .Lk
    leaq    (%rcx,%rsi,8), %rcx
    decq    %rdi
    jnz     .Li
    vzeroupper
    pop     %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
