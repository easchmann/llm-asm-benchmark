    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # rdi = n
    # xmm0 = alpha
    # xmm1 = beta
    # rsi = A
    # rdx = B
    # rcx = tmp
    # r8  = x
    # r9  = y
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13

    testq   %rdi, %rdi
    jle     .Ldone

    # broadcast alpha/beta
    vbroadcastsd %xmm0, %ymm14     # not strictly needed, keep scalars
    vmovsd  %xmm0, %xmm0, %xmm12   # alpha in xmm12
    vmovsd  %xmm1, %xmm1, %xmm13   # beta in xmm13

    movq    %rdi, %r10             # n
    movq    %rsi, %r11             # A row ptr
    movq    %rdx, %rbx             # B row ptr
    shlq    $3, %rdi               # rowbytes = n*8
    movq    %rdi, %r13             # r13 = n*8
    xorq    %r12, %r12             # i = 0

.Lrow:
    vxorpd  %xmm2, %xmm2, %xmm2    # accA (ymm2)
    vxorpd  %xmm3, %xmm3, %xmm3    # accB (ymm3)
    vxorpd  %xmm4, %xmm4, %xmm4    # accA2
    vxorpd  %xmm5, %xmm5, %xmm5    # accB2
    xorq    %rax, %rax             # j = 0

    movq    %r10, %rbp
    andq    $-8, %rbp              # n8 = n & ~7
    jz      .Ltail4_setup

.Lloop8:
    vmovupd (%r8,%rax,8), %ymm6
    vmovupd 32(%r8,%rax,8), %ymm7
    vmovupd (%r11,%rax,8), %ymm8
    vmovupd 32(%r11,%rax,8), %ymm9
    vmovupd (%rbx,%rax,8), %ymm10
    vmovupd 32(%rbx,%rax,8), %ymm11
    vfmadd231pd %ymm6, %ymm8, %ymm2
    vfmadd231pd %ymm7, %ymm9, %ymm4
    vfmadd231pd %ymm6, %ymm10, %ymm3
    vfmadd231pd %ymm7, %ymm11, %ymm5
    addq    $8, %rax
    cmpq    %rbp, %rax
    jb      .Lloop8

.Ltail4_setup:
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    movq    %r10, %rbp
    andq    $-4, %rbp              # n4 = n & ~3
    cmpq    %rbp, %rax
    jae     .Ltail1

.Lloop4:
    vmovupd (%r8,%rax,8), %ymm6
    vmovupd (%r11,%rax,8), %ymm8
    vmovupd (%rbx,%rax,8), %ymm10
    vfmadd231pd %ymm6, %ymm8, %ymm2
    vfmadd231pd %ymm6, %ymm10, %ymm3
    addq    $4, %rax
    cmpq    %rbp, %rax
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
    jae     .Lstore

.Lloop1:
    vmovsd  (%r8,%rax,8), %xmm6
    vmovsd  (%r11,%rax,8), %xmm8
    vmovsd  (%rbx,%rax,8), %xmm10
    vfmadd231sd %xmm6, %xmm8, %xmm2
    vfmadd231sd %xmm6, %xmm10, %xmm3
    incq    %rax
    cmpq    %r10, %rax
    jb      .Lloop1

.Lstore:
    vmovsd  %xmm2, (%rcx,%r12,8)       # tmp[i]
    vmulsd  %xmm12, %xmm2, %xmm2       # alpha*tmp[i]
    vfmadd231sd %xmm13, %xmm3, %xmm2   # + beta*y_partial
    vmovsd  %xmm2, (%r9,%r12,8)

    addq    %r13, %r11
    addq    %r13, %rbx
    incq    %r12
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
