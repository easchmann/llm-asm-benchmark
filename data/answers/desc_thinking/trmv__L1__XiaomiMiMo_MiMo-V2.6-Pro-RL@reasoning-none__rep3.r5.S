    .text
    .globl trmv
    .type trmv, @function
trmv:
    # rdi = n, rsi = L, rdx = x, rcx = y
    xorl    %r8d, %r8d

.Lrow:
    cmpq    %rdi, %r8
    jge     .Ldone

    movq    %r8, %rax
    imulq   %rdi, %rax
    leaq    (%rsi,%rax,8), %r9       # &L[i][0]
    movq    %r8, %r10
    addq    $1, %r10                 # len = i+1

    vpxor   %ymm8, %ymm8, %ymm8
    vpxor   %ymm9, %ymm9, %ymm9
    vpxor   %ymm10, %ymm10, %ymm10
    vpxor   %ymm11, %ymm11, %ymm11

    movq    %r10, %r11
    shrq    $5, %r11                 # nblk = len / 32
    movq    %r10, %rax
    andq    $31, %rax                # rem = len % 32

    movq    %rdx, %r12               # x cursor

    testq   %r11, %r11
    jz      .Ltail2

.Lvec:
    vmovupd (%r9), %ymm0
    vmovupd (%r12), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm8, %ymm8

    vmovupd 32(%r9), %ymm0
    vmovupd 32(%r12), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm9, %ymm9

    vmovupd 64(%r9), %ymm0
    vmovupd 64(%r12), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm10, %ymm10

    vmovupd 96(%r9), %ymm0
    vmovupd 96(%r12), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm11, %ymm11

    addq    $128, %r9
    addq    $128, %r12
    subq    $1, %r11
    jg      .Lvec

    vaddpd  %ymm9, %ymm8, %ymm8
    vaddpd  %ymm11, %ymm10, %ymm10
    vaddpd  %ymm10, %ymm8, %ymm8

.Ltail2:
    movq    %rax, %r11
    shrq    $3, %r11                 # n8 = rem / 8
    andq    $7, %rax                 # rem2 = rem % 8

    testq   %r11, %r11
    jz      .LtailA

.Ly8:
    vmovupd (%r9), %ymm0
    vmovupd (%r12), %ymm1
    vmulpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm0, %ymm8, %ymm8
    addq    $32, %r9
    addq    $32, %r12
    subq    $1, %r11
    jg      .Ly8

.LtailA:
    testq   %rax, %rax
    jz      .Lreduce

    movq    %rax, %r11
    shrq    $1, %r11                 # npairs
    jz      .Lodd

.Lpair:
    movupd  (%r9), %xmm0
    movupd  (%r12), %xmm1
    mulpd   %xmm1, %xmm0
    addpd   %xmm0, %xmm8
    addq    $16, %r9
    addq    $16, %r12
    subq    $1, %r11
    jg      .Lpair

.Lodd:
    testq   $1, %rax
    jz      .Lreduce
    movsd   (%r9), %xmm0
    mulsd   (%r12), %xmm0
    addsd   %xmm0, %xmm8

.Lreduce:
    # ymm8 holds partial sums across 8 lanes
    vextractf128 $1, %ymm8, %xmm1
    addpd   %xmm1, %xmm8             # xmm8[0..3] = 4 partials

    movhlps %xmm8, %xmm1             # xmm1 = [p2, p3, ...]
    addpd   %xmm1, %xmm8             # xmm8 = [p0+p2, p1+p3, ...]

    movapd  %xmm8, %xmm1             # save [A, B, ...]
    shufpd  $1, %xmm8, %xmm8         # xmm8 = [B, A, ...]
    addsd   %xmm1, %xmm8             # xmm8[0] = A + B

    movsd   %xmm8, (%rcx)

    addq    $8, %rcx
    addq    $1, %r8
    jmp     .Lrow

.Ldone:
    ret
    .size trmv, .-trmv
    .section .note.GNU-stack, "", @progbits
