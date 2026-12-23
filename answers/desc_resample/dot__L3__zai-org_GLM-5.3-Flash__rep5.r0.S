/* double dot(long n, const double *x, const double *y)
 * AT&T syntax, x86-64 System V, GNU assembler.
 * Uses AVX (256-bit) with 4 accumulators, then 4-wide chunks,
 * then a scalar tail. No AVX-512, no FMA.
 */
    .text
    .globl  dot
    .type   dot, @function
dot:
    /* rdi = n, rsi = x, rdx = y */

    /* Zero the four vector accumulators (full ymm lanes) */
    vpxor   %xmm0, %xmm0, %xmm0
    vpxor   %xmm1, %xmm1, %xmm1
    vpxor   %xmm2, %xmm2, %xmm2
    vpxor   %xmm3, %xmm3, %xmm3

    /* Scalar tail accumulator */
    vxorpd  %xmm8, %xmm8, %xmm8

    /* ---- Main loop: process 16 doubles per iteration ---- */
.Lblock16:
    cmpq    $16, %rdi
    jb      .Lblock4
    vmovupd   0(%rsi), %ymm4
    vmovupd  32(%rsi), %ymm5
    vmovupd  64(%rsi), %ymm6
    vmovupd  96(%rsi), %ymm7
    vmulpd    0(%rdx), %ymm4, %ymm4
    vmulpd   32(%rdx), %ymm5, %ymm5
    vmulpd   64(%rdx), %ymm6, %ymm6
    vmulpd   96(%rdx), %ymm7, %ymm7
    vaddpd   %ymm4, %ymm0, %ymm0
    vaddpd   %ymm5, %ymm1, %ymm1
    vaddpd   %ymm6, %ymm2, %ymm2
    vaddpd   %ymm7, %ymm3, %ymm3
    addq    $128, %rsi
    addq    $128, %rdx
    subq    $16, %rdi
    jmp     .Lblock16

    /* ---- 4 doubles per iteration ---- */
.Lblock4:
    cmpq    $4, %rdi
    jb      .Ltail
    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     .Lblock4

    /* ---- Scalar tail: 1..3 remaining elements ---- */
.Ltail:
    testq   %rdi, %rdi
    je      .Lhsum
.Ltail_loop:
    vmovsd  (%rsi), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm8, %xmm8
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jnz     .Ltail_loop

    /* ---- Horizontal reduction ---- */
.Lhsum:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0     /* two identical partial sums in xmm0 */
    vunpckhpd %xmm0, %xmm0, %xmm1   /* high double into low lane */
    vaddsd  %xmm1, %xmm0, %xmm0     /* final vector sum in xmm0 */
    vaddsd  %xmm8, %xmm0, %xmm0     /* add scalar tail */
    vzeroupper
    ret

    .size   dot, .-dot
    .section .note.GNU-stack,"",@progbits
