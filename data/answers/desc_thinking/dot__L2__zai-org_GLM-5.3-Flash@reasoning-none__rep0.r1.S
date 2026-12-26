/*
 * double dot(long n, const double *x, const double *y)
 *
 * System V AMD64 / GNU as, AT&T syntax.
 *   n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0 (low double).
 *
 * Computes sum_{i<n} x[i]*y[i].
 * AVX 256-bit main loop: 16 doubles per iteration with four
 * accumulators, then a 4-wide AVX loop, then a scalar tail.
 *
 * AVX pitfall handled here (the previous version's bug): a VEX.128
 * (xmm-destination) instruction zeroes bits 255:128 of the
 * corresponding YMM register.  Therefore no scalar (VEX.128) op may
 * ever write the vector accumulator %xmm0/%ymm0 while its upper half
 * still holds partial sums.  Scalar products go into a dedicated
 * register %xmm5 and are folded in only after the 256-bit lanes have
 * been extracted from %ymm0.  All quad-loop accumulation uses
 * VEX.256 (vaddpd ymm) which writes the full 256 bits.
 *
 * Only reads x[0..n-1], y[0..n-1]; no calls; no AVX-512.
 */

    .text
    .p2align 4
    .globl  dot
    .type   dot, @function

dot:
    /* Zero accumulators (all ymm regs are caller-saved in SysV ABI). */
    vxorps  %ymm0, %ymm0, %ymm0
    vxorps  %ymm1, %ymm1, %ymm1
    vxorps  %ymm2, %ymm2, %ymm2
    vxorps  %ymm3, %ymm3, %ymm3
    vxorps  %ymm5, %ymm5, %ymm5     /* scalar accumulator (lane 0) */

    /* %r8 = x + floor(n/16)*128 : one-past-the-end of 16-wide part. */
    movq    %rdi, %rax
    shrq    $4, %rax
    shlq    $7, %rax
    leaq    (%rsi,%rax), %r8

    cmpq    %r8, %rsi
    jae     .Lmain_end

    .p2align 5
.Lmain_loop:
    /* 16 doubles per iteration: load x, multiply by y, accumulate. */
    vmovupd    0(%rsi), %ymm6
    vmovupd   32(%rsi), %ymm7
    vmovupd   64(%rsi), %ymm8
    vmovupd   96(%rsi), %ymm9
    vmulpd     0(%rdx), %ymm6, %ymm6
    vmulpd    32(%rdx), %ymm7, %ymm7
    vmulpd    64(%rdx), %ymm8, %ymm8
    vmulpd    96(%rdx), %ymm9, %ymm9
    vaddpd  %ymm6, %ymm0, %ymm0
    vaddpd  %ymm7, %ymm1, %ymm1
    vaddpd  %ymm8, %ymm2, %ymm2
    vaddpd  %ymm9, %ymm3, %ymm3
    addq    $128, %rsi
    addq    $128, %rdx
    cmpq    %r8, %rsi
    jb      .Lmain_loop

.Lmain_end:
    /* Remaining element count = n mod 16 (rsi/rdx already advanced). */
    andq    $15, %rdi

    cmpq    $4, %rdi
    jb      .Ltail

    .p2align 5
.Lquad_loop:
    /* 4 doubles per iteration; 256-bit ops only -> upper bits safe. */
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

    .p2align 5
.Lscalar_loop:
    vmovsd  (%rsi), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm5, %xmm5     /* dedicated xmm acc, NOT xmm0 */
    addq    $8, %rsi
    addq    $8, %rdx
    subq    $1, %rdi
    jne     .Lscalar_loop

.Lreduce:
    /* Fold the four 256-bit lane accumulators. */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    /* Horizontal sum of the two 128-bit halves (before killing high). */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     /* lanes: (l0+l2, l1+l3) */
    /* Upper half already extracted; safe to write xmm0 with VEX.128. */
    vaddsd  %xmm5, %xmm0, %xmm0     /* add scalar tail into lane 0 */
    vhaddpd %xmm0, %xmm0, %xmm0     /* low lane = total sum */

    vzeroupper
    ret

    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
