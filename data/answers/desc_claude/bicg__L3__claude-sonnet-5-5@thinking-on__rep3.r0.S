    .text
    .globl bicg
    .type bicg, @function
bicg:
    movq    8(%rsp), %rax           # r
    pushq   %rbx
    leaq    -3(%rdi), %rbx          # vector loop limit: j < m-3
    vxorpd  %xmm0, %xmm0, %xmm0
    xorq    %r10, %r10
.Lz:
    cmpq    %rdi, %r10
    jge     .Lzd
    vmovsd  %xmm0, (%rcx,%r10,8)
    incq    %r10
    jmp     .Lz
.Lzd:
    xorq    %r11, %r11              # i
.Lrow:
    cmpq    %rsi, %r11
    jge     .Ldone
    vbroadcastsd (%rax,%r11,8), %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %r10, %r10              # j
.Lvec:
    cmpq    %rbx, %r10
    jge     .Lred
    vmovupd (%rdx,%r10,8), %ymm3
    vmovupd (%r9,%r10,8), %ymm4
    vmulpd  %ymm3, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  (%rcx,%r10,8), %ymm3, %ymm3
    vmovupd %ymm3, (%rcx,%r10,8)
    addq    $4, %r10
    jmp     .Lvec
.Lred:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
.Ltail:
    cmpq    %rdi, %r10
    jge     .Lrowend
    vmovsd  (%rdx,%r10,8), %xmm3
    vmulsd  (%r9,%r10,8), %xmm3, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  (%rcx,%r10,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rcx,%r10,8)
    incq    %r10
    jmp     .Ltail
.Lrowend:
    vmovsd  %xmm2, (%r8,%r11,8)
    leaq    (%rdx,%rdi,8), %rdx
    incq    %r11
    jmp     .Lrow
.Ldone:
    vzeroupper
    popq    %rbx
    ret
    .size bicg, .-bicg
    .section .note.GNU-stack,"",@progbits
