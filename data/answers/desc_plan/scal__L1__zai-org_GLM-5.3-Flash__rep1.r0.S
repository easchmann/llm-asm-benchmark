/*
 * void scal(long n, double a, double *x)
 *
 * System V AMD64 (Linux): n in %rdi, a in %xmm0, x in %rsi.
 * AVX (256-bit) implementation: processes 4 doubles per vector
 * iteration, then handles the 0..3 leftover elements scalar-wise.
 * No AVX-512, no calls, no stack frame, nothing callee-saved.
 */
    .text
    .globl  scal
    .type   scal, @function
scal:
    /* Broadcast the scalar a (already in %xmm0) to all 4 lanes. */
    vbroadcastsd %xmm0, %ymm0

    /* Block start index candidate = n - 4; if negative there is no
       full 4-double block, go straight to the scalar tail. */
    subq    $4, %rdi
    js      .Ltail

.Lvec_loop:
    /* Load 4 doubles at (%rsi): bytes [RSI, RSI+31]. */
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm1
    vmovupd %ymm1, (%rsi)
    addq    $32, %rsi
    subq    $4, %rdi
    jns     .Lvec_loop

.Ltail:
    /* On exit %rdi is in [-4,-1]; leftover count = %rdi + 4 (0..3).
       (If we jumped straight here from the n < 4 check, %rdi = n - 4,
       so leftover = n, which is also correct.) */
    leaq    4(%rdi), %rdi
    testq   %rdi, %rdi
    je      .Ldone
.Ltail_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)
    addq    $8, %rsi
    subq    $1, %rdi
    jnz     .Ltail_loop

.Ldone:
    vzeroupper
    ret
    .size   scal, .-scal
