    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    xorl    %r10d, %r10d
1:
    movq    $0, (%r8,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jb      1b

    leaq    0(,%rsi,8), %r10        # row stride in bytes
    leaq    -3(%rsi), %rax          # vector loop limit (n-3)

.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r11d, %r11d
.Ldot4:
    cmpq    %rax, %r11
    jge     .Ldot4end
    vmovupd (%rdx,%r11,8), %ymm1
    vmulpd  (%rcx,%r11,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
    jmp     .Ldot4
.Ldot4end:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ldot1:
    cmpq    %rsi, %r11
    jge     .Ldotdone
    vmovsd  (%rdx,%r11,8), %xmm1
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
    jmp     .Ldot1
.Ldotdone:
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    vbroadcastsd %xmm0, %ymm2

    xorl    %r11d, %r11d
.Lupd4:
    cmpq    %rax, %r11
    jge     .Lupd4end
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm1
    vaddpd  (%r8,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r11,8)
    addq    $4, %r11
    jmp     .Lupd4
.Lupd4end:
.Lupd1:
    cmpq    %rsi, %r11
    jge     .Lupddone
    vmulsd  (%rdx,%r11,8), %xmm2, %xmm1
    vaddsd  (%r8,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r11,8)
    incq    %r11
    jmp     .Lupd1
.Lupddone:
    addq    %r10, %rdx
    decq    %rdi
    jnz     .Lrow

    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
