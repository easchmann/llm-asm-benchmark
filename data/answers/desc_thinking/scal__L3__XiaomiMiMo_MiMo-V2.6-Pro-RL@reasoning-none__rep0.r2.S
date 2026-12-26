    .text
    .globl scal
    .type scal, @function
scal:
    # Arguments (System V AMD64 ABI):
    # rdi = long n
    # xmm0 = double a
    # rsi = double *x

    # Broadcast 'a' to all 4 elements of ymm0
    vbroadcastsd %xmm0, %ymm0

    # Choose loop entry based on n
    cmpq    $4, %rdi
    jl      .Lremainder

.Lvector:
    # Multiply 4 doubles at once and store back
    vmulpd  (%rsi), %ymm0, %ymm1
    vmovupd %ymm1, (%rsi)

    addq    $32, %rsi
    subq    $4, %rdi

    cmpq    $4, %rdi
    jge     .Lvector

    # Avoid AVX-SSE transition penalty
    vzeroupper

    testq   %rdi, %rdi
    jz      .Ldone

.Lremainder:
    # Multiply one double at a time (SSE2)
    mulsd   (%rsi), %xmm0
    movsd   %xmm0, (%rsi)

    addq    $8, %rsi

    decq    %rdi
    jnz     .Lremainder

.Ldone:
    ret
    .size scal, .-scal
