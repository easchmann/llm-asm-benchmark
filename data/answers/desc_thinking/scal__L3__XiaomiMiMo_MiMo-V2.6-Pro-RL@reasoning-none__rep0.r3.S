    .text
    .globl scal
    .type scal, @function
scal:
    # Arguments (System V AMD64 ABI):
    # rdi = long n
    # xmm0 = double a
    # rsi = double *x

    # Broadcast 'a' to all 4 elements of ymm0 (ymm0[127:0] mirrors xmm0)
    vbroadcastsd %xmm0, %ymm0

    # Vector loop: process 4 doubles at a time while n >= 4
    cmpq    $4, %rdi
    jl      .Lremainder

.Lvector:
    vmulpd  (%rsi), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)

    addq    $32, %rsi
    subq    $4, %rdi

    cmpq    $4, %rdi
    jge     .Lvector

    vzeroupper

    testq   %rdi, %rdi
    jz      .Ldone

.Lremainder:
    # Multiply one double at a time, keeping 'a' in xmm0 untouched
    movsd   (%rsi), %xmm1
    mulsd   %xmm0, %xmm1
    movsd   %xmm1, (%rsi)

    addq    $8, %rsi

    decq    %rdi
    jnz     .Lremainder

.Ldone:
    ret
    .size scal, .-scal
