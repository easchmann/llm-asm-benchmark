/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 / GNU as, AT&T syntax.
 *   n -> rdi, x -> rsi, y -> rdx, result -> xmm0 (double).
 *
 * Computes sum_{i<n} x[i]*y[i].
 * Uses AVX 256-bit vectors: main loop over 16 doubles per iteration with
 * four accumulators, then a loop over blocks of 4 doubles, then a scalar
 * tail for the remaining 0-3 elements.  Only reads within [x, x+n) and
 * [y, y+n); no calls; no AVX-512.
 */

    .text
    .p2align 4
    .globl  dot
    .type   dot, @function

dot:
    /* Zero four 4-lane accumulators (all ymm regs are caller-saved). */
    vxorps  %ymm0, %ymm0, %ymm0
    vxorps  %ymm1, %ymm1, %ymm1
    vxorps  %ymm2, %ymm2, %ymm2
    vxorps  %ymm3, %ymm3, %ymm3

    /* r8 = x + floor(n/16)*128 : one-past-the-end of the 16-wide region. */
    movq    %rdi, %rax
    shrq    $4, %rax
    shlq    $7, %rax
    leaq    (%rsi,%rax), %r8

    cmpq    %r8, %rsi
    jae     .Lmain_end

    .p2align 5
.Lmain_loop:
    /* 16 doubles per iteration: 4 x (load x, multiply by y, accumulate). */
    vmovupd    0(%rsi), %ymm4
    vmovupd   32(%rsi), %ymm5
    vmovupd   64(%rsi), %ymm6
    vmovupd   96(%rsi), %ymm7
    vmulpd     0(%rdx), %ymm4, %ymm4
    vmulpd    32(%rdx), %ymm5, %ymm5
    vmulpd    64(%rdx), %ymm6, %ymm6
    vmulpd    96(%rdx), %ymm7, %ymm7
    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    addq    $128, %rsi
    addq    $128, %rdx
    cmpq    %r8, %rsi
    jb      .Lmain_loop

.Lmain_end:
    /* Remaining element count = n mod 16 (rsi/rdx already advanced). */
    andq    $15, %rdi

    cmpq    $4, %rdi
    jb      .Ltail
.Lquad_loop:
    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jae     .Lquad_loop

.Ltail:
    testq   %rdi, %rdi
    je      .Lreduce
.Lscalar_loop:
    vmovsd  (%rsi), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rdi
    jne     .Lscalar_loop

.Lreduce:
    /* Fold the four lane accumulators. */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    /* Horizontal sum of the two 128-bit halves, then the two lanes. */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
