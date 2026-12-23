    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    vbroadcastsd %xmm1, %ymm1
.Li:
    # scale row of C by beta
    xorl    %eax, %eax
.Lsc4:
    leaq    4(%rax), %rbx
    cmpq    %rsi, %rbx
    ja      .Lsct
    vmulpd  (%rcx,%rax,8), %ymm1, %ymm3
    vmovupd %ymm3, (%rcx,%rax,8)
    movq    %rbx, %rax
    jmp     .Lsc4
.Lsct:
    cmpq    %rsi, %rax
    jae     .Lscd
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm3
    vmovsd  %xmm3, (%rcx,%rax,8)
    incq    %rax
    jmp     .Lsct
.Lscd:
    movq    %r9, %r10
    xorl    %r11d, %r11d
.Lk:
    vmulsd  (%r8,%r11,8), %xmm0, %xmm4
    vbroadcastsd %xmm4, %ymm5
    xorl    %eax, %eax
.Lj4:
    leaq    4(%rax), %rbx
    cmpq    %rsi, %rbx
    ja      .Ljt
    vmovupd (%r10,%rax,8), %ymm6
    vmulpd  %ymm5, %ymm6, %ymm6
    vaddpd  (%rcx,%rax,8), %ymm6, %ymm6
    vmovupd %ymm6, (%rcx,%rax,8)
    movq    %rbx, %rax
    jmp     .Lj4
.Ljt:
    cmpq    %rsi, %rax
    jae     .Ljd
    vmulsd  (%r10,%rax,8), %xmm4, %xmm6
    vaddsd  (%rcx,%rax,8), %xmm6, %xmm6
    vmovsd  %xmm6, (%rcx,%rax,8)
    incq    %rax
    jmp     .Ljt
.Ljd:
    leaq    (%r10,%rsi,8), %r10
    incq    %r11
    cmpq    %rdx, %r11
    jb      .Lk
    leaq    (%rcx,%rsi,8), %rcx
    leaq    (%r8,%rdx,8), %r8
    decq    %rdi
    jnz     .Li
    vzeroupper
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
