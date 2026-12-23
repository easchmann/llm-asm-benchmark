    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    xorl    %eax, %eax
    xorq    %r10, %r10
.Lzero:
    movq    %rax, (%r8,%r10,8)
    incq    %r10
    cmpq    %rsi, %r10
    jl      .Lzero

    movq    %rsi, %r11
    andq    $-4, %r11            # n rounded down to multiple of 4
    movq    %rsi, %rax
    shlq    $3, %rax             # row stride in bytes

.Lrow:
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %r10, %r10
.Ldot:
    cmpq    %r11, %r10
    jge     .Ldotdone
    vmovupd (%rdx,%r10,8), %ymm1
    vmulpd  (%rcx,%r10,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r10
    jmp     .Ldot
.Ldotdone:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
.Ldottail:
    cmpq    %rsi, %r10
    jge     .Ldotend
    vmovsd  (%rdx,%r10,8), %xmm1
    vmulsd  (%rcx,%r10,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r10
    jmp     .Ldottail
.Ldotend:
    vmovsd  %xmm0, (%r9)
    addq    $8, %r9
    vbroadcastsd %xmm0, %ymm2

    xorq    %r10, %r10
.Lupd:
    cmpq    %r11, %r10
    jge     .Lupdtail
    vmulpd  (%rdx,%r10,8), %ymm2, %ymm1
    vaddpd  (%r8,%r10,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r10,8)
    addq    $4, %r10
    jmp     .Lupd
.Lupdtail:
    cmpq    %rsi, %r10
    jge     .Lupdend
    vmulsd  (%rdx,%r10,8), %xmm2, %xmm1
    vaddsd  (%r8,%r10,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r10,8)
    incq    %r10
    jmp     .Lupdtail
.Lupdend:
    addq    %rax, %rdx
    decq    %rdi
    jnz     .Lrow

    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
