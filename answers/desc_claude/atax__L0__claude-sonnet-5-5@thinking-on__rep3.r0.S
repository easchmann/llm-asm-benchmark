    .text
    .globl atax
    .type atax, @function
atax:
    # rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
    xorl    %r11d, %r11d
    vxorpd  %xmm0, %xmm0, %xmm0
.Lzero:
    vmovsd  %xmm0, (%r8,%r11,8)
    incq    %r11
    cmpq    %rsi, %r11
    jb      .Lzero

    movq    %rsi, %rax
    andq    $-4, %rax            # vector limit
    xorl    %r10d, %r10d         # i
.Lrow:
    # dot product
    vxorpd  %ymm0, %ymm0, %ymm0
    xorl    %r11d, %r11d
    jmp     .Ldot_chk
.Ldot_v:
    vmovupd (%rdx,%r11,8), %ymm1
    vmulpd  (%rcx,%r11,8), %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %r11
.Ldot_chk:
    cmpq    %rax, %r11
    jb      .Ldot_v
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    jmp     .Ldot_tchk
.Ldot_t:
    vmovsd  (%rdx,%r11,8), %xmm1
    vmulsd  (%rcx,%r11,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %r11
.Ldot_tchk:
    cmpq    %rsi, %r11
    jb      .Ldot_t
    vmovsd  %xmm0, (%r9,%r10,8)

    # y += A[i,:] * tmp[i]
    vbroadcastsd %xmm0, %ymm2
    xorl    %r11d, %r11d
    jmp     .Lupd_chk
.Lupd_v:
    vmulpd  (%rdx,%r11,8), %ymm2, %ymm1
    vaddpd  (%r8,%r11,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r8,%r11,8)
    addq    $4, %r11
.Lupd_chk:
    cmpq    %rax, %r11
    jb      .Lupd_v
    jmp     .Lupd_tchk
.Lupd_t:
    vmulsd  (%rdx,%r11,8), %xmm0, %xmm1
    vaddsd  (%r8,%r11,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r8,%r11,8)
    incq    %r11
.Lupd_tchk:
    cmpq    %rsi, %r11
    jb      .Lupd_t

    leaq    (%rdx,%rsi,8), %rdx
    incq    %r10
    cmpq    %rdi, %r10
    jb      .Lrow

    vzeroupper
    ret
    .size atax, .-atax
    .section .note.GNU-stack,"",@progbits
