/*
 * axpy(long n, double a, const double *x, double *y)
 * y = a*x + y
 *
 * Autovectorized-style implementation with:
 *  - 4x unrolled AVX body
 *  - 4x AVX main loop
 *  - 2x SSE tail
 *  - scalar tail
 */

    .globl  axpy
    .text
    .type axpy, @function
    .p2align 4

axpy:
    /* rdi = n, xmm0 = a, rsi = x, rdx = y */

    /* Broadcast the scalar a into all 4 lanes of ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* If n >= 16, use 4x unrolled loop */
    cmpq        $16, %rdi
    jb          .loop4

/* ---- 4x unrolled AVX loop: 16 doubles per iteration ---- */
    .p2align 4
.loop16:
    vmovupd     (%rsi), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm1
    vaddpd      (%rdx), %ymm1, %ymm1
    vmovupd     %ymm1, (%rdx)

    vmovupd     32(%rsi), %ymm2
    vmulpd      %ymm0, %ymm2, %ymm2
    vaddpd      32(%rdx), %ymm2, %ymm2
    vmovupd     %ymm2, 32(%rdx)

    vmovupd     64(%rsi), %ymm3
    vmulpd      %ymm0, %ymm3, %ymm3
    vaddpd      64(%rdx), %ymm3, %ymm3
    vmovupd     %ymm3, 64(%rdx)

    vmovupd     96(%rsi), %ymm4
    vmulpd      %ymm0, %ymm4, %ymm4
    vaddpd      96(%rdx), %ymm4, %ymm4
    vmovupd     %ymm4, 96(%rdx)

    addq        $128, %rsi
    addq        $128, %rdx

    subq        $16, %rdi
    cmpq        $16, %rdi
    jae         .loop16

/* ---- 4x AVX loop: 4 doubles per iteration ---- */
    .p2align 4
.loop4:
    cmpq        $4, %rdi
    jb          .tail2

    vmovupd     (%rsi), %ymm1
    vmulpd      %ymm0, %ymm1, %ymm1
    vaddpd      (%rdx), %ymm1, %ymm1
    vmovupd     %ymm1, (%rdx)

    addq        $32, %rsi
    addq        $32, %rdx
    subq        $4, %rdi
    jmp         .loop4

/* ---- 2x SSE2 tail: 2 doubles per iteration ---- */
    .p2align 4
.tail2:
    cmpq        $2, %rdi
    jb          .tail_scalar

    vmovupd     (%rsi), %xmm5
    vmulpd      %xmm0, %xmm5, %xmm5
    vaddpd      (%rdx), %xmm5, %xmm5
    vmovupd     %xmm5, (%rdx)

    addq        $16, %rsi
    addq        $16, %rdx
    subq        $2, %rdi

/* ---- 1x scalar tail ---- */
    .p2align 4
.tail_scalar:
    testq       %rdi, %rdi
    jz          .done

    vmulsd      (%rsi), %xmm0, %xmm5
    vaddsd      (%rdx), %xmm5, %xmm5
    vmovsd      %xmm5, (%rdx)

.done:
    vzeroupper
    ret

    .size axpy, .-axpy
