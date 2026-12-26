    .text
    .globl scal
    .type   scal, @function

scal:
    # rdi = n, xmm0 = a, rsi = x
    testq   %rdi, %rdi
    jz      .Lreturn

    # Save a for scalar tail
    vmovapd %xmm0, %xmm2

    # Broadcast a into 4 lanes (AVX)
    vbroadcastsd %xmm0, %ymm1

    # Vector loop: process 4 doubles at a time
    movq    %rdi, %rcx
    shrq    $2, %rcx              # rcx = n / 4
    je      .Lscalar_start        # if n < 4, skip

.Lvector_loop:
    vmovupd (%rsi), %ymm0         # load 4 doubles
    vmulpd  %ymm1, %ymm0, %ymm0   # multiply by a
    vmovupd %ymm0, (%rsi)         # store back
    addq    $32, %rsi             # advance pointer by 4*8 bytes
    decq    %rcx
    jnz     .Lvector_loop

.Lscalar_start:
    andq    $3, %rdi              # remainder = n % 4
    jz      .Lreturn

.Lscalar_loop:
    vmovsd  (%rsi), %xmm0         # load double
    vmulsd  %xmm2, %xmm0, %xmm0   # multiply by a
    vmovsd  %xmm0, (%rsi)         # store back
    addq    $8, %rsi
    decq    %rdi
    jnz     .Lscalar_loop

.Lreturn:
    vzeroupper                    # clear upper YMM bits
    ret

    .size scal, .-scal
