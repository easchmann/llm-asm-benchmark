# void scal(long n, double a, double *x)
# x[i] *= a for i in [0, n)
# System V AMD64: n -> rdi, a -> xmm0, x -> rsi
# Uses AVX (256-bit) for the main loop, scalar SSE for the remainder.

    .text
    .globl  scal
    .type   scal, @function
scal:
    # Keep a scalar copy of 'a' for the tail loop
    vmovapd %xmm0, %xmm3

    # rax = n & 3  (remainder count)
    movq    %rdi, %rax
    andq    $3, %rax

    # r8 = n - (n & 3)  (number of elements handled vectorized)
    movq    %rdi, %r8
    subq    %rax, %r8

    # Broadcast 'a' to all four lanes of ymm0
    vbroadcastsd %xmm0, %ymm0

    testq   %r8, %r8
    jz      .Ltail

.Lvec_loop:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    subq    $4, %r8
    jnz     .Lvec_loop

.Ltail:
    testq   %rax, %rax
    jz      .Ldone

.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm3, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    subq    $1, %rax
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size   scal, . - scal
