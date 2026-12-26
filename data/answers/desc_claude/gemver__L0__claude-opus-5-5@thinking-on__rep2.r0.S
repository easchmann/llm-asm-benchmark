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
    movq    72(%rsp), %r12          # y
    movq    80(%rsp), %r13          # z

    vbroadcastsd %xmm0, %ymm14      # alpha
    vbroadcastsd %xmm1, %ymm15      # beta

    leaq    0(,%rdi,8), %rbx        # row stride in bytes
    movq    %rdi, %r14
    andq    $-4, %r14               # n rounded down to multiple of 4

    # ---------- Loop 1: A += u1*v1^T + u2*v2^T ----------
    xorl    %eax, %eax
    movq    %rsi, %rbp
.L1i:
    vbroadcastsd (%rdx,%rax,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%rax,8), %ymm3    # u2[i]
    xorl    %r15d, %r15d
    jmp     .L1vc
.L1v:
    vmulpd  (%rcx,%r15,8), %ymm2, %ymm4
    vaddpd  (%rbp,%r15,8), %ymm4, %ymm4
    vmulpd  (%r9,%r15,8), %ymm3, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rbp,%r15,8)
    addq    $4, %r15
.L1vc:
    cmpq    %r14, %r15
    jl      .L1v
    jmp     .L1sc
.L1s:
    vmulsd  (%rcx,%r15,8), %xmm2, %xmm4
    vaddsd  (%rbp,%r15,8), %xmm4, %xmm4
    vmulsd  (%r9,%r15,8), %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  %xmm4, (%rbp,%r15,8)
    incq    %r15
.L1sc:
    cmpq    %rdi, %r15
    jl      .L1s
    addq    %rbx, %rbp
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L1i

    # ---------- Loop 2: x[i] += beta*A[j][i]*y[j] (j outer) ----------
    xorl    %eax, %eax
    movq    %rsi, %rbp
.L2j:
    vbroadcastsd (%r12,%rax,8), %ymm2   # y[j]
    xorl    %r15d, %r15d
    jmp     .L2vc
.L2v:
    vmulpd  (%rbp,%r15,8), %ymm15, %ymm4
    vmulpd  %ymm2, %ymm4, %ymm4
    vaddpd  (%r11,%r15,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r15,8)
    addq    $4, %r15
.L2vc:
    cmpq    %r14, %r15
    jl      .L2v
    jmp     .L2sc
.L2s:
    vmulsd  (%rbp,%r15,8), %xmm15, %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vaddsd  (%r11,%r15,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%r15,8)
    incq    %r15
.L2sc:
    cmpq    %rdi, %r15
    jl      .L2s
    addq    %rbx, %rbp
    incq    %rax
    cmpq    %rdi, %rax
    jl      .L2j

    # ---------- Loop 3: x += z ----------
    xorl    %r15d, %r15d
    jmp     .L3vc
.L3v:
    vmovupd (%r11,%r15,8), %ymm4
    vaddpd  (%r13,%r15,8), %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%r15,8)
    addq    $4, %r15
.L3vc:
    cmpq    %r14, %r15
    jl      .L3v
    jmp     .L3sc
.L3s:
    vmovsd  (%r11,%r15,8), %xmm4
    vaddsd  (%r13,%r15,8), %xmm4, %xmm4
    vmovsd  %xmm4, (%r11,%r15,8)
    incq    %r15
.L3sc:
    cmpq    %rdi, %r15
    jl      .L3s

    # ---------- Loop 4: w[i] += alpha*A[i][j]*x[j] ----------
    xorl    %eax, %eax
    movq    %rsi, %rbp
    jmp     .L4bc
.L4b:
    leaq    (%rbp,%rbx), %r8
    leaq    (%r8,%rbx), %r9
    leaq    (%r9,%rbx), %rcx
    vmovupd (%r10,%rax,8), %ymm0
    xorl    %r15d, %r15d
.L4bj:
    vmovsd  (%rbp,%r15,8), %xmm4
    vmovhpd (%r8,%r15,8), %xmm4, %xmm4
    vmovsd  (%r9,%r15,8), %xmm5
    vmovhpd (%rcx,%r15,8), %xmm5, %xmm5
    vinsertf128 $1, %xmm5, %ymm4, %ymm4
    vmulpd  %ymm14, %ymm4, %ymm4
    vbroadcastsd (%r11,%r15,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    incq    %r15
    cmpq    %rdi, %r15
    jl      .L4bj
    vmovupd %ymm0, (%r10,%rax,8)
    leaq    (%rcx,%rbx), %rbp
    addq    $4, %rax
.L4bc:
    cmpq    %r14, %rax
    jl      .L4b
    jmp     .L4rc
.L4r:
    vmovsd  (%r10,%rax,8), %xmm0
    xorl    %r15d, %r15d
.L4rj:
    vmulsd  (%rbp,%r15,8), %xmm14, %xmm4
    vmulsd  (%r11,%r15,8), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    incq    %r15
    cmpq    %rdi, %r15
    jl      .L4rj
    vmovsd  %xmm0, (%r10,%rax,8)
    addq    %rbx, %rbp
    incq    %rax
.L4rc:
    cmpq    %rdi, %rax
    jl      .L4r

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
