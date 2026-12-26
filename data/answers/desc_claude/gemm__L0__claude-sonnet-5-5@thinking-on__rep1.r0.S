    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    vbroadcastsd %xmm1, %ymm1        # beta
.Li:
    xorq    %r10, %r10
.Lsv:
    leaq    4(%r10), %rbx
    cmpq    %rsi, %rbx
    ja      .Lst
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rcx,%r10,8)
    movq    %rbx, %r10
    jmp     .Lsv
.Lst:
    cmpq    %rsi, %r10
    jae     .Lsd
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%rcx,%r10,8)
    incq    %r10
    jmp     .Lst
.Lsd:
    movq    %r9, %r11                # B row pointer
    xorl    %eax, %eax               # k
.Lk:
    cmpq    %rdx, %rax
    jae     .Lkd
    vmulsd  (%r8,%rax,8), %xmm0, %xmm3
    vbroadcastsd %xmm3, %ymm3
    xorq    %r10, %r10
.Lj4:
    leaq    4(%r10), %rbx
    cmpq    %rsi, %rbx
    ja      .Ljt
    vmulpd  (%r11,%r10,8), %ymm3, %ymm4
    vaddpd  (%rcx,%r10,8), %ymm4, %ymm4
    vmovupd %ymm4, (%rcx,%r10,8)
    movq    %rbx, %r10
    jmp     .Lj4
.Ljt:
    cmpq    %rsi, %r10
    jae     .Ljd
    vmulsd  (%r11,%r10,8), %xmm3, %xmm4
    vaddsd  (%rcx,%r10,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%rcx,%r10,8)
    incq    %r10
    jmp     .Ljt
.Ljd:
    leaq    (%r11,%rsi,8), %r11
    incq    %rax
    jmp     .Lk
.Lkd:
    leaq    (%r8,%rdx,8), %r8
    leaq    (%rcx,%rsi,8), %rcx
    decq    %rdi
    jnz     .Li
    vzeroupper
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
