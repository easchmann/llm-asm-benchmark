    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # rdi = n, xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13

    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %r10          # n
    movq    %rsi, %r11          # A row pointer
    movq    %rdx, %rbx          # B row pointer
    xorq    %r12, %r12          # i = 0

    # broadcast alpha, beta
    vbroadcastsd %xmm0, %ymm14  # not needed as ymm, but fine
    vmovapd %xmm0, %xmm14
    vmovapd %xmm1, %xmm15

    movq    %r10, %r13
    shlq    $3, %r13            # row stride in bytes = n*8

.Lrow:
    vxorpd  %ymm2, %ymm2, %ymm2     # acc A (tmp)
    vxorpd  %ymm3, %ymm3, %ymm3     # acc B (y)
    vxorpd  %ymm4, %ymm4, %ymm4
    vxorpd  %ymm5, %ymm5, %ymm5

    xorq    %rax, %rax              # j = 0
    movq    %r10, %rsi              # remaining count helper

    # main loop: 8 elements at a time
    movq    %r10, %rdx
    andq    $-8, %rdx               # n8 = n & ~7
    testq   %rdx, %rdx
    je      .Ltail4

.Lloop8:
    vmovupd (%r8,%rax,8), %ymm6
    vmovupd 32(%r8,%rax,8), %ymm7
    vmovupd (%r11,%rax,8), %ymm8
    vmovupd 32(%r11,%rax,8), %ymm9
    vmovupd (%rbx,%rax,8), %ymm10
    vmovupd 32(%rbx,%rax,8), %ymm11

    vmulpd  %ymm6, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  %ymm7, %ymm9, %ymm9
    vaddpd  %ymm9, %ymm4, %ymm4
    vmulpd  %ymm6, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm3, %ymm3
    vmulpd  %ymm7, %ymm11, %ymm11
    vaddpd  %ymm11, %ymm5, %ymm5

    addq    $8, %rax
    cmpq    %rdx, %rax
    jb      .Lloop8

.Ltail4:
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    movq    %r10, %rdx
    andq    $-4, %rdx               # n4 = n & ~3
    cmpq    %rdx, %rax
    jae     .Ltail1

.Lloop4:
    vmovupd (%r8,%rax,8), %ymm6
    vmovupd (%r11,%rax,8), %ymm8
    vmovupd (%rbx,%rax,8), %ymm10
    vmulpd  %ymm6, %ymm8, %ymm8
    vaddpd  %ymm8, %ymm2, %ymm2
    vmulpd  %ymm6, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm3, %ymm3
    addq    $4, %rax
    cmpq    %rdx, %rax
    jb      .Lloop4

.Ltail1:
    # horizontal reduce ymm2 -> xmm2, ymm3 -> xmm3
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2

    vextractf128 $1, %ymm3, %xmm7
    vaddpd  %xmm7, %xmm3, %xmm3
    vunpckhpd %xmm3, %xmm3, %xmm7
    vaddsd  %xmm7, %xmm3, %xmm3

    cmpq    %r10, %rax
    jae     .Lfinish

.Lloop1:
    vmovsd  (%r8,%rax,8), %xmm6
    vmovsd  (%r11,%rax,8), %xmm8
    vmovsd  (%rbx,%rax,8), %xmm10
    vmulsd  %xmm6, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm2, %xmm2
    vmulsd  %xmm6, %xmm10, %xmm10
    vaddsd  %xmm10, %xmm3, %xmm3
    addq    $1, %rax
    cmpq    %r10, %rax
    jb      .Lloop1

.Lfinish:
    vmovsd  %xmm2, (%rcx,%r12,8)        # tmp[i]
    vmulsd  %xmm14, %xmm2, %xmm2        # alpha*tmp[i]
    vmulsd  %xmm15, %xmm3, %xmm3        # beta*y_acc
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r9,%r12,8)

    addq    %r13, %r11
    addq    %r13, %rbx
    addq    $1, %r12
    cmpq    %r10, %r12
    jb      .Lrow

.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size gesummv, .-gesummv
