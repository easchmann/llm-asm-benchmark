    .text
    .globl axpy
    .type axpy, @function
axpy:
    # arguments: rdi = n, xmm0 = a, rsi = x, rdx = y

    testq   %rdi, %rdi
    jz      .Lreturn

    # Broadcast scalar 'a' (in xmm0) across all 4 lanes of ymm1
    vbroadcastsd %xmm0, %ymm1

    movq    %rdi, %rcx
    shrq    $2, %rcx                # rcx = n / 4

    testq   %rcx, %rcx
    jz      .Lscalar_setup

.Lvector_loop:
    vmovupd (%rsi), %ymm2          # load x[i..i+3]
    vmovupd (%rdx), %ymm3          # load y[i..i+3]
    vmulpd  %ymm1, %ymm2, %ymm4    # a * x
    vaddpd  %ymm3, %ymm4, %ymm4    # + y
    vmovupd %ymm4, (%rdx)          # store back to y
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lvector_loop

.Lscalar_setup:
    movq    %rdi, %rcx
    andq    $3, %rcx               # remainder = n % 4
    jz      .Lfinish

.Lscalar_loop:
    movsd   (%rsi), %xmm2
    movsd   (%rdx), %xmm3
    vmulsd  %xmm2, %xmm0, %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    movsd   %xmm4, (%rdx)
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Lfinish:
    vzeroupper

.Lreturn:
    ret
    .size axpy, .-axpy
