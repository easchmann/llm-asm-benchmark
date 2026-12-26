    .text
    .globl gesummv
    .type gesummv, @function
gesummv:
    # rdi = n
    # xmm0 = alpha, xmm1 = beta
    # rsi = A, rdx = B, rcx = tmp, r8 = x, r9 = y
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13

    testq   %rdi, %rdi
    jle     .Ldone

    # broadcast alpha and beta
    vbroadcastsd    %xmm0, %ymm14       # alpha (we only use low lane via xmm)
    vbroadcastsd    %xmm1, %ymm15       # beta

    movq    %rdi, %r10                  # n
    movq    %rdi, %r11
    shlq    $3, %r11                    # n*8 = row stride in bytes

    xorq    %r12, %r12                  # i = 0
    movq    %rsi, %rbx                  # A row ptr
    movq    %rdx, %rbp                  # B row ptr

.Lrow_loop:
    vxorpd  %ymm2, %ymm2, %ymm2         # acc A (ymm)
    vxorpd  %ymm3, %ymm3, %ymm3         # acc B (ymm)
    vxorpd  %ymm4, %ymm4, %ymm4         # acc A 2nd
    vxorpd  %ymm5, %ymm5, %ymm5         # acc B 2nd

    xorq    %r13, %r13                  # j = 0

    # ---- unrolled by 8 ----
    movq    %r10, %rax
    andq    $-8, %rax                   # limit8 = n & ~7
    testq   %rax, %rax
    je      .Ltail4_setup

.Lloop8:
    vmovupd (%r8,%r13,8), %ymm6
    vmovupd 32(%r8,%r13,8), %ymm7
    vmovupd (%rbx,%r13,8), %ymm8
    vmovupd 32(%rbx,%r13,8), %ymm9
    vmovupd (%rbp,%r13,8), %ymm10
    vmovupd 32(%rbp,%r13,8), %ymm11
    vfmadd231pd %ymm6, %ymm8, %ymm2
    vfmadd231pd %ymm7, %ymm9, %ymm4
    vfmadd231pd %ymm6, %ymm10, %ymm3
    vfmadd231pd %ymm7, %ymm11, %ymm5
    addq    $8, %r13
    cmpq    %rax, %r13
    jb      .Lloop8

.Ltail4_setup:
    vaddpd  %ymm4, %ymm2, %ymm2
    vaddpd  %ymm5, %ymm3, %ymm3

    # ---- remaining multiples of 4 ----
    movq    %r10, %rax
    andq    $-4, %rax                   # limit4 = n & ~3
    cmpq    %rax, %r13
    jae     .Ltail1

.Lloop4:
    vmovupd (%r8,%r13,8), %ymm6
    vmovupd (%rbx,%r13,8), %ymm8
    vmovupd (%rbp,%r13,8), %ymm10
    vfmadd231pd %ymm6, %ymm8, %ymm2
    vfmadd231pd %ymm6, %ymm10, %ymm3
    addq    $4, %r13
    cmpq    %rax, %r13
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

    cmpq    %r10, %r13
    jae     .Lrow_finish

.Lloop1:
    vmovsd  (%r8,%r13,8), %xmm6
    vmovsd  (%rbx,%r13,8), %xmm8
    vmovsd  (%rbp,%r13,8), %xmm10
    vfmadd231sd %xmm6, %xmm8, %xmm2
    vfmadd231sd %xmm6, %xmm10, %xmm3
    incq    %r13
    cmpq    %r10, %r13
    jb      .Lloop1

.Lrow_finish:
    # tmp[i] = s1 (A*x), y[i] = alpha*s1 + beta*s2
    vmovsd  %xmm2, (%rcx,%r12,8)
    vmulsd  %xmm14, %xmm2, %xmm2
    vfmadd231sd %xmm15, %xmm3, %xmm2
    vmovsd  %xmm2, (%r9,%r12,8)

    addq    %r11, %rbx
    addq    %r11, %rbp
    incq    %r12
    cmpq    %r10, %r12
    jb      .Lrow_loop

    vzeroupper
.Ldone:
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size gesummv, .-gesummv
    .section .note.GNU-stack,"",@progbits
