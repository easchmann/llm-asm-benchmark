    .text
    .globl syrk
    .type syrk, @function
syrk:
    pushq   %r12
    movq    %rsi, %r12
    andq    $-4, %r12            # m rounded down to multiple of 4
    movq    %rcx, %r10           # A row i pointer
    xorl    %r8d, %r8d           # i = 0
.Li_loop:
    xorl    %r9d, %r9d           # j = 0
    movq    %rcx, %r11           # A row j pointer
.Lj_loop:
    vxorpd  %ymm2, %ymm2, %ymm2
    xorl    %eax, %eax
.Lvec:
    cmpq    %r12, %rax
    jge     .Lvec_done
    vmovupd (%r10,%rax,8), %ymm4
    vmulpd  (%r11,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    addq    $4, %rax
    jmp     .Lvec
.Lvec_done:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
.Ltail:
    cmpq    %rsi, %rax
    jge     .Ltail_done
    vmovsd  (%r10,%rax,8), %xmm4
    vmulsd  (%r11,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    incq    %rax
    jmp     .Ltail
.Ltail_done:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  (%rdx,%r9,8), %xmm5
    vmulsd  %xmm1, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmovsd  %xmm2, (%rdx,%r9,8)
    leaq    (%r11,%rsi,8), %r11
    incq    %r9
    cmpq    %r8, %r9
    jle     .Lj_loop
    leaq    (%r10,%rsi,8), %r10
    leaq    (%rdx,%rdi,8), %rdx
    incq    %r8
    cmpq    %rdi, %r8
    jl      .Li_loop
    vzeroupper
    popq    %r12
    ret
    .size syrk, .-syrk
    .section .note.GNU-stack,"",@progbits
