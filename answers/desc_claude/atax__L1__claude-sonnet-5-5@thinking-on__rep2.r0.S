    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    xor     %eax, %eax
.Lzero:
    movq    $0, (%r8,%rax,8)
    inc     %rax
    cmp     %rsi, %rax
    jne     .Lzero

    xor     %r10d, %r10d            # i = 0
    lea     -4(%rsi), %r11          # n-4
.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %eax, %eax
.Ldot4:
    cmp     %r11, %rax
    jg      .Ldot4end
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $4, %rax
    jmp     .Ldot4
.Ldot4end:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ldot1:
    cmp     %rsi, %rax
    jge     .Ldotdone
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    inc     %rax
    jmp     .Ldot1
.Ldotdone:
    vmovsd  %xmm0, (%r9,%r10,8)
    vbroadcastsd %xmm0, %ymm1

    xor     %eax, %eax
.Lupd4:
    cmp     %r11, %rax
    jg      .Lupd4end
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  (%r8,%rax,8), %ymm2, %ymm2
    vmovupd %ymm2, (%r8,%rax,8)
    add     $4, %rax
    jmp     .Lupd4
.Lupd4end:
.Lupd1:
    cmp     %rsi, %rax
    jge     .Lupddone
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vaddsd  (%r8,%rax,8), %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rax,8)
    inc     %rax
    jmp     .Lupd1
.Lupddone:
    lea     (%rdx,%rsi,8), %rdx
    inc     %r10
    cmp     %rdi, %r10
    jl      .Lrow

    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
