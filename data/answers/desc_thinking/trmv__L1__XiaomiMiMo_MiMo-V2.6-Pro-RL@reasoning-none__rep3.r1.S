    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L (row pointer), rdx = x, rcx = y
    xorl    %r8d, %r8d

.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone

    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r9      # r9 = &L[i][0]

    vpxor   %ymm8, %ymm8, %ymm8
    vpxor   %ymm9, %ymm9, %ymm9
    vpxor   %ymm10, %ymm10, %ymm10
    vpxor   %ymm11, %ymm11, %ymm11

    movq    %r8, %r10
    addq    $1, %r10                # len = i + 1
    movq    %r10, %r11
    shrq    $3, %r11                # nvec = len / 8
    movq    %r10, %rax
    andq    $7, %rax                # rem = len % 8

    testq   %r11, %r11
    jz      .Ltail

    movq    %rdx, %r13
.Lvec:
    vmovupd (%r9), %ymm0
    vmovupd (%r13), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm8, %ymm8

    vmovupd 32(%r9), %ymm0
    vmovupd 32(%r13), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm9, %ymm9

    vmovupd 64(%r9), %ymm0
    vmovupd 64(%r13), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm10, %ymm10

    vmovupd 96(%r9), %ymm0
    vmovupd 96(%r13), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm11, %ymm11

    addq    $128, %r9
    addq    $128, %r13
    subq    $1, %r11
    jg      .Lvec

    vaddpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm11, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm8, %ymm8

    vextractf128 $1, %ymm8, %xmm1
    vaddpd  %ymm1, %ymm8, %ymm8

.Ltail:
    testq   %rax, %rax
    jz      .Lreduce

    vmovupd (%r9), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm8, %ymm8

    addq    $32, %r9
    addq    $32, %rdx
    subq    $4, %rax
    jle     .Lreduce

    vmovsd  (%r9), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8
    cmpq    $1, %rax
    jle     .Lreduce

    vmovsd  8(%r9), %xmm0
    vmulsd  8(%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8
    cmpq    $2, %rax
    jle     .Lreduce

    vmovsd  16(%r9), %xmm0
    vmulsd  16(%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %xmm8, %xmm8

.Lreduce:
    vunpckhpd %xmm8, %xmm8, %xmm1
    vaddsd  %xmm1, %xmm8, %xmm8
    movhlps %xmm8, %xmm1
    vaddsd  %xmm1, %xmm8, %xmm8
    movhlps %xmm8, %xmm1
    vaddsd  %xmm1, %xmm8, %xmm8

    movsd   %xmm8, (%rcx,%r8,8)
    addq    $1, %r8
    jmp     .Lrow

.Ldone:
    vzeroupper
    ret

    .size trmv, .-trmv
    .section .note.GNU-stack, "", @progbits
