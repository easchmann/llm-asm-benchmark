    .text
    .globl bicg
    .type bicg, @function
bicg:
    pushq   %rbx
    movq    16(%rsp), %r11          # r (7th argument; shifted by the push)
    movq    %rdi, %rbx
    andq    $-4, %rbx               # m rounded down to a multiple of 4
    vxorpd  %xmm5, %xmm5, %xmm5
    xorq    %r10, %r10
.Lzero:
    vmovsd  %xmm5, (%rcx,%r10,8)
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lzero
    xorq    %rax, %rax
.Lrow:
    vbroadcastsd (%r11,%rax,8), %ymm3
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10
.Lvloop:
    cmpq    %rbx, %r10
    jge     .Lvdone
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  (%r9,%r10,8), %ymm1, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmulpd  %ymm3, %ymm1, %ymm1
    vaddpd  (%rcx,%r10,8), %ymm1, %ymm1
    vmovupd %ymm1, (%rcx,%r10,8)
    addq    $4, %r10
    jmp     .Lvloop
.Lvdone:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ltail:
    cmpq    %rdi, %r10
    jge     .Ltdone
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%r9,%r10,8), %xmm1, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vmulsd  %xmm3, %xmm1, %xmm1
    vaddsd  (%rcx,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%rcx,%r10,8)
    incq    %r10
    jmp     .Ltail
.Ltdone:
    vmovsd  %xmm0, (%r8,%rax,8)
    leaq    (%rdx,%rdi,8), %rdx
    incq    %rax
    cmpq    %rsi, %rax
    jl      .Lrow
    vzeroupper
    popq    %rbx
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
