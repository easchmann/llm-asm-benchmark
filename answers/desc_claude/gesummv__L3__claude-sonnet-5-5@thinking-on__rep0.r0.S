    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    movq    %rdi, %r11
    shlq    $3, %r11            # row stride in bytes
    movq    %rdi, %rcx
    andq    $-4, %rcx           # vector limit
    xorq    %r10, %r10          # i
.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    xorq    %rax, %rax
.Lvec:
    cmpq    %rcx, %rax
    jge     .Lreduce
    vmovupd (%r8,%rax,8), %ymm4
    vmulpd  (%rsi,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vmulpd  (%rdx,%rax,8), %ymm4, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    addq    $4, %rax
    jmp     .Lvec
.Lreduce:
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm4, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
.Ltail:
    cmpq    %rdi, %rax
    jge     .Ldone
    vmovsd  (%r8,%rax,8), %xmm4
    vmulsd  (%rsi,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm2, %xmm2
    vmulsd  (%rdx,%rax,8), %xmm4, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    incq    %rax
    jmp     .Ltail
.Ldone:
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r10,8)
    addq    %r11, %rsi
    addq    %r11, %rdx
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrow
    vzeroupper
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
