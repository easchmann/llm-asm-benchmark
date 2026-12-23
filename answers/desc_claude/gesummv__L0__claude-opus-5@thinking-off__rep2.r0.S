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

    vbroadcastsd    %xmm0, %ymm14       # alpha (only low used later)
    vbroadcastsd    %xmm1, %ymm15       # beta

    movq    %rdi, %r10
    shlq    $3, %r10                    # row stride in bytes = n*8

    movq    %rsi, %r11                  # A row pointer
    movq    %rdx, %rbx                  # B row pointer
    xorq    %r12, %r12                  # i = 0

.Lrow:
    # accumulators
    vxorpd  %ymm2, %ymm2, %ymm2         # tmp acc (A)
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4         # y acc (B)
    vxorpd  %ymm5, %ymm5, %ymm5

    xorq    %rax, %rax                  # j = 0
    movq    %rdi, %r13
    andq    $-8, %r13                   # n rounded down to multiple of 8
    jz      .Ltail4_pre

.Lloop8:
    vmovupd (%r8,%rax,8), %ymm6
    vmovupd 32(%r8,%rax,8), %ymm7
    vmovupd (%r11,%rax,8), %ymm8
    vmovupd 32(%r11,%rax,8), %ymm9
    vmovupd (%rbx,%rax,8), %ymm10
    vmovupd 32(%rbx,%rax,8), %ymm11
    vfmadd231pd %ymm6, %ymm8, %ymm2
    vfmadd231pd %ymm7, %ymm9, %ymm3
    vfmadd231pd %ymm6, %ymm10, %ymm4
    vfmadd231pd %ymm7, %ymm11, %ymm5
    addq    $8, %rax
    cmpq    %r13, %rax
    jb      .Lloop8

.Ltail4_pre:
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm4, %ymm4

    # 4-wide tail
    movq    %rdi, %r13
    andq    $-4, %r13
    cmpq    %r13, %rax
    jae     .Ltail1

.Lloop4:
    vmovupd (%r8,%rax,8), %ymm6
    vmovupd (%r11,%rax,8), %ymm8
    vmovupd (%rbx,%rax,8), %ymm10
    vfmadd231pd %ymm6, %ymm8, %ymm2
    vfmadd231pd %ymm6, %ymm10, %ymm4
    addq    $4, %rax
    cmpq    %r13, %rax
    jb      .Lloop4

.Ltail1:
    # horizontal sums
    vextractf128 $1, %ymm2, %xmm6
    vaddpd  %xmm6, %xmm2, %xmm2
    vunpckhpd %xmm2, %xmm2, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2         # xmm2 = tmp scalar

    vextractf128 $1, %ymm4, %xmm7
    vaddpd  %xmm7, %xmm4, %xmm4
    vunpckhpd %xmm4, %xmm4, %xmm7
    vaddsd  %xmm7, %xmm4, %xmm4         # xmm4 = y scalar

    cmpq    %rdi, %rax
    jae     .Lreduce

.Lloop1:
    vmovsd  (%r8,%rax,8), %xmm6
    vmovsd  (%r11,%rax,8), %xmm8
    vmovsd  (%rbx,%rax,8), %xmm10
    vfmadd231sd %xmm6, %xmm8, %xmm2
    vfmadd231sd %xmm6, %xmm10, %xmm4
    addq    $1, %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Lreduce:
    vmovsd  %xmm2, (%rcx,%r12,8)        # tmp[i] (scratch, harmless)
    vmulsd  %xmm15, %xmm4, %xmm4        # beta * y
    vfmadd132sd %xmm14, %xmm4, %xmm2    # alpha*tmp + beta*y
    vmovsd  %xmm2, (%r9,%r12,8)

    addq    %r10, %r11
    addq    %r10, %rbx
    addq    $1, %r12
    cmpq    %rdi, %r12
    jb      .Lrow

.Ldone:
    vzeroupper
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
