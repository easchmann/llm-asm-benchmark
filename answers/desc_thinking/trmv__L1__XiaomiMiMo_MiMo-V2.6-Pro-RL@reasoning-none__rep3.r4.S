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
    jmp     .Lmaterialize

.Ltail:
    testq   %rax, %rax
    jnz     1f
    # nothing to do; ymm8 already zero
    jmp     .Lmaterialize

1:
    movq    %rax, %r11
    andq    $-2, %r11               # npairs*2, in elements
    jz      .Lodd

.Lpair:
    movupd  (%r9), %xmm0
    movupd  (%rdx), %xmm1
    mulpd   %xmm1, %xmm0
    addpd   %xmm0, %xmm8
    addq    $16, %r9
    addq    $16, %rdx
    subq    $2, %r11
    jg      .Lpair

.Lodd:
    testq   $1, %rax
    jz      .Lmaterialize
    movsd   (%r9), %xmm0
    mulsd   (%rdx), %xmm0
    addsd   %xmm0, %xmm8

.Lmaterialize:
    vextractf128 $1, %ymm8, %xmm1   # upper 4 scattered partials
    addpd   %xmm1, %xmm8            # 4 partials in xmm8[0..3]
    movhlps %xmm8, %xmm1            # xmm1 = [h2, h3]
    addpd   %xmm1, %xmm8            # xmm8 = [h0+h2, h1+h3, ...]
    movsd   %xmm8, %xmm1            # xmm1 = [h0+h2, ?]
    swapdd  %xmm8, %xmm8            # not needed: use shufpd instead
    # simple scalar cross-lane: extract h1+h3 and add
    unpckhpd %xmm8, %xmm1           # xmm1[0] = h1+h3
    addsd   %xmm1, %xmm8            # xmm8[0] = total sum
    movsd   %xmm8, (%rcx)

    addq    $8, %rcx
    addq    $1, %r8
    jmp     .Lrow

.Ldone:
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack, "", @progbits
