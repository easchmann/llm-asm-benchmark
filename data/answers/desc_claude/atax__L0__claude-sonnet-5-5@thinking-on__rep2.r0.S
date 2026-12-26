    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    xorl    %eax, %eax
.Lzero:
    movq    $0, (%r8,%rax,8)
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Lzero

    movq    %rdx, %r11          # current row pointer
    movq    %rsi, %rdx
    andq    $-4, %rdx           # n rounded down to multiple of 4
    xorl    %r10d, %r10d        # i = 0
.Lrow:
    vxorpd  %xmm0, %xmm0, %xmm0
    xorl    %eax, %eax
.Ldot:
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  (%rcx,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rsi, %rax
    jb      .Ldot
    vmovsd  %xmm0, (%r9,%r10,8)
    vbroadcastsd %xmm0, %ymm2

    xorl    %eax, %eax
.Lvec:
    cmpq    %rdx, %rax
    jae     .Lvecdone
    vmovupd (%r11,%rax,8), %ymm1
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  (%r8,%rax,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%rax,8)
    addq    $4, %rax
    jmp     .Lvec
.Lvecdone:
.Ltail:
    cmpq    %rsi, %rax
    jae     .Ltaildone
    vmovsd  (%r11,%rax,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  (%r8,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%rax,8)
    incq    %rax
    jmp     .Ltail
.Ltaildone:
    leaq    (%r11,%rsi,8), %r11
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
