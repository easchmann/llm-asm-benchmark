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

.Lvec:
    vmovupd (%r9), %ymm0
    vmovupd (%rdx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm8, %ymm8

    vmovupd 32(%r9), %ymm0
    vmovupd 32(%rdx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm9, %ymm9

    vmovupd 64(%r9), %ymm0
    vmovupd 64(%rdx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm10, %ymm10

    vmovupd 96(%r9), %ymm0
    vmovupd 96(%rdx), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm11, %ymm11

    addq    $128, %r9
    addq    $128, %rdx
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

    vmovsd  (%r9), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %ymm8, %ymm8
    addq    $8, %r9
    addq    $8, %rdx
    subq    $1, %rax
    jz      .Lreduce

    vmovsd  (%r9), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %ymm8, %ymm8
    addq    $8, %r9
    addq    $8, %rdx
    subq    $1, %rax
    jz      .Lreduce

    vmovsd  (%r9), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %ymm8, %ymm8
    addq    $8, %r9
    addq    $8, %rdx
    subq    $1, %rax
    jz      .Lreduce

    vmovsd  (%r9), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %ymm8, %ymm8
    addq    $8, %r9
    addq    $8, %rdx
    subq    $1, %rax
    jz      .Lreduce

    vmovsd  (%r9), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %ymm8, %ymm8
    addq    $8, %r9
    addq    $8, %rdx
    subq    $1, %rax
    jz      .Lreduce

    vmovsd  (%r9), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %ymm8, %ymm8
    addq    $8, %r9
    addq    $8, %rdx
    subq    $1, %rax
    jz      .Lreduce

    vmovsd  (%r9), %xmm0
    vmulsd  (%rdx), %xmm0, %xmm0
    vaddsd  %xmm0, %ymm8, %ymm8
    addq    $8, %r9
    addq    $8, %rdx

.Lreduce:
    vextractf128 $1, %ymm8, %xmm1
    vaddpd  %ymm8, %xmm1, %xmm8      # mix upper/lower half -> off. FINE? no
    # upper-to-lower via shuffles/arithmetic: element-based excludes none but summation
    # must include ALL elements exactly once.

    # lower came into xmm1, use pointer is adapted now for y? You can unrelated
    # forward store: rebuilding bound
    vzeroupper
    addq    $1, %r8
    jmp     .Lrow

.Ldone:
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack, "", @progbits
