    .text
    .globl gemm
    .type gemm, @function
gemm:
    pushq   %rbx
    pushq   %r12
    vbroadcastsd %xmm1, %ymm1
    leaq    (,%rsi,8), %r11
.Li:
    xorq    %r10, %r10
.Ls4:
    leaq    4(%r10), %r12
    cmpq    %rsi, %r12
    jg      .Ls1
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm2
    vmovupd %ymm2, (%rcx,%r10,8)
    movq    %r12, %r10
    jmp     .Ls4
.Ls1:
    cmpq    %rsi, %r10
    jge     .Lsd
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%rcx,%r10,8)
    incq    %r10
    jmp     .Ls1
.Lsd:
    xorl    %ebx, %ebx
    movq    %r9, %rax
.Lk:
    vmulsd  (%r8,%rbx,8), %xmm0, %xmm2
    vbroadcastsd %xmm2, %ymm2
    xorq    %r10, %r10
.Lj4:
    leaq    4(%r10), %r12
    cmpq    %rsi, %r12
    jg      .Lj1
    vmulpd  (%rax,%r10,8), %ymm2, %ymm3
    vaddpd  (%rcx,%r10,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r10,8)
    movq    %r12, %r10
    jmp     .Lj4
.Lj1:
    cmpq    %rsi, %r10
    jge     .Ljd
    vmulsd  (%rax,%r10,8), %xmm2, %xmm3
    vaddsd  (%rcx,%r10,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%r10,8)
    incq    %r10
    jmp     .Lj1
.Ljd:
    addq    %r11, %rax
    incq    %rbx
    cmpq    %rdx, %rbx
    jl      .Lk
    addq    %r11, %rcx
    leaq    (%r8,%rdx,8), %r8
    decq    %rdi
    jnz     .Li
    vzeroupper
    popq    %r12
    popq    %rbx
    ret
    .size gemm, .-gemm
    .section .note.GNU-stack,"",@progbits
