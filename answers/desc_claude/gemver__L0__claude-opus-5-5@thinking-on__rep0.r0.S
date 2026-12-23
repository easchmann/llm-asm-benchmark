    .text
    .globl gemver
    .type gemver, @function
gemver:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    56(%rsp), %r10          # w
    movq    64(%rsp), %r11          # x
    movq    72(%rsp), %r14          # y
    leaq    (,%rdi,8), %r13         # row stride in bytes
    vbroadcastsd %xmm0, %ymm0       # alpha
    vbroadcastsd %xmm1, %ymm1       # beta
    movq    %rdi, %r15
    andq    $-4, %r15               # vector limit

    # ---------- Loop 1: A += u1*v1^T + u2*v2^T ----------
    movq    %rsi, %r12
    xorl    %ebx, %ebx
.L1i:
    vbroadcastsd (%rdx,%rbx,8), %ymm2
    vbroadcastsd (%r8,%rbx,8), %ymm3
    xorl    %eax, %eax
    jmp     .L1vc
.L1v:
    vmulpd  (%rcx,%rax,8), %ymm2, %ymm4
    vmulpd  (%r9,%rax,8), %ymm3, %ymm5
    vaddpd  (%r12,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r12,%rax,8)
    addq    $4, %rax
.L1vc:
    cmpq    %r15, %rax
    jb      .L1v
    jmp     .L1sc
.L1s:
    vmulsd  (%rcx,%rax,8), %xmm2, %xmm4
    vmulsd  (%r9,%rax,8), %xmm3, %xmm5
    vaddsd  (%r12,%rax,8), %xmm4, %xmm4
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%r12,%rax,8)
    incq    %rax
.L1sc:
    cmpq    %rdi, %rax
    jb      .L1s
    addq    %r13, %r12
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .L1i

    # ---------- Loop 2: x[i] += beta*A[j][i]*y[j] (j outer) ----------
    movq    %rsi, %r12
    xorl    %ebx, %ebx
.L2j:
    vbroadcastsd (%r14,%rbx,8), %ymm7
    xorl    %eax, %eax
    jmp     .L2vc
.L2v:
    vmulpd  (%r12,%rax,8), %ymm1, %ymm4
    vmulpd  %ymm7, %ymm4, %ymm4
    vaddpd  (%r11,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
.L2vc:
    cmpq    %r15, %rax
    jb      .L2v
    jmp     .L2sc
.L2s:
    vmulsd  (%r12,%rax,8), %xmm1, %xmm4
    vmulsd  %xmm7, %xmm4, %xmm4
    vaddsd  (%r11,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    incq    %rax
.L2sc:
    cmpq    %rdi, %rax
    jb      .L2s
    addq    %r13, %r12
    incq    %rbx
    cmpq    %rdi, %rbx
    jb      .L2j

    # ---------- Loop 3: x += z ----------
    movq    80(%rsp), %rbx          # z
    xorl    %eax, %eax
    jmp     .L3vc
.L3v:
    vmovupd (%r11,%rax,8), %ymm4
    vaddpd  (%rbx,%rax,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)
    addq    $4, %rax
.L3vc:
    cmpq    %r15, %rax
    jb      .L3v
    jmp     .L3sc
.L3s:
    vmovsd  (%r11,%rax,8), %xmm4
    vaddsd  (%rbx,%rax,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%rax,8)
    incq    %rax
.L3sc:
    cmpq    %rdi, %rax
    jb      .L3s

    # ---------- Loop 4: w[i] += alpha*A[i][j]*x[j] ----------
    movq    %rsi, %r12
    xorl    %ebx, %ebx
    jmp     .L4bc
.L4b:
    leaq    (%r12,%r13), %rbp
    leaq    (%rbp,%r13), %r14
    leaq    (%r14,%r13), %rdx
    vmovsd  (%r10,%rbx,8), %xmm4
    vmovsd  8(%r10,%rbx,8), %xmm5
    vmovsd  16(%r10,%rbx,8), %xmm6
    vmovsd  24(%r10,%rbx,8), %xmm7
    xorl    %eax, %eax
.L4j:
    vmovsd  (%r11,%rax,8), %xmm8
    vmulsd  (%r12,%rax,8), %xmm0, %xmm9
    vmulsd  (%rbp,%rax,8), %xmm0, %xmm10
    vmulsd  (%r14,%rax,8), %xmm0, %xmm11
    vmulsd  (%rdx,%rax,8), %xmm0, %xmm12
    vmulsd  %xmm8, %xmm9, %xmm9
    vmulsd  %xmm8, %xmm10, %xmm10
    vmulsd  %xmm8, %xmm11, %xmm11
    vmulsd  %xmm8, %xmm12, %xmm12
    vaddsd  %xmm9, %xmm4, %xmm4
    vaddsd  %xmm10, %xmm5, %xmm5
    vaddsd  %xmm11, %xmm6, %xmm6
    vaddsd  %xmm12, %xmm7, %xmm7
    incq    %rax
    cmpq    %rdi, %rax
    jb      .L4j
    vmovsd  %xmm4, (%r10,%rbx,8)
    vmovsd  %xmm5, 8(%r10,%rbx,8)
    vmovsd  %xmm6, 16(%r10,%rbx,8)
    vmovsd  %xmm7, 24(%r10,%rbx,8)
    leaq    (%rdx,%r13), %r12
    addq    $4, %rbx
.L4bc:
    cmpq    %r15, %rbx
    jb      .L4b
    jmp     .L4rc
.L4r:
    vmovsd  (%r10,%rbx,8), %xmm4
    xorl    %eax, %eax
.L4rj:
    vmulsd  (%r12,%rax,8), %xmm0, %xmm9
    vmulsd  (%r11,%rax,8), %xmm9, %xmm9
    vaddsd  %xmm9, %xmm4, %xmm4
    incq    %rax
    cmpq    %rdi, %rax
    jb      .L4rj
    vmovsd  %xmm4, (%r10,%rbx,8)
    addq    %r13, %r12
    incq    %rbx
.L4rc:
    cmpq    %rdi, %rbx
    jb      .L4r

    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size gemver, .-gemver
    .section .note.GNU-stack,"",@progbits
