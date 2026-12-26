/*
 * dot.S — dot product for x86-64 Linux (System V ABI), GNU assembler, AT&T syntax.
 *
 * double dot(long n, const double *x, const double *y);
 *
 * Uses AVX (256-bit) for the bulk of the work with four vector accumulators,
 * an 8-wide AVX middle loop, and a scalar tail loop. x and y are treated as
 * unaligned (no alignment assumption). n is a runtime value (n >= 1).
 * No calls, no AVX-512.
 */
    .text
    .p2align 4
    .globl dot
    .type dot, @function
dot:
    /* rdi = n, rsi = x, rdx = y */

    vxorps  %ymm0, %ymm0, %ymm0          /* acc0 */
    vxorps  %ymm1, %ymm1, %ymm1          /* acc1 */
    vxorps  %ymm2, %ymm2, %ymm2          /* acc2 */
    vxorps  %ymm3, %ymm3, %ymm3          /* acc3 (low lane doubles as scalar acc) */

    movq    %rdi, %rax
    shr     $5, %rax                     /* number of 32-element blocks */
    je      .Lmid

    .p2align 4
.Lloop32:
    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm5
    vmulpd  32(%rdx), %ymm5, %ymm5
    vaddpd  %ymm5, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm6
    vmulpd  64(%rdx), %ymm6, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm7
    vmulpd  96(%rdx), %ymm7, %ymm7
    vaddpd  %ymm7, %ymm3, %ymm3

    add     $128, %rsi
    add     $128, %rdx
    dec     %rax
    jne     .Lloop32

.Lmid:
    and     $31, %rdi                    /* rdi = remaining element count (0..31) */
    movq    %rdi, %rcx
    shr     $3, %rcx                     /* number of full 8-element chunks */
    and     $7, %rdi                     /* rdi = scalar leftover (0..7) */
    test    %rcx, %rcx
    je      .Lscalar

    .p2align 4
.Lloop8:
    vmovupd (%rsi), %ymm4
    vmulpd  (%rdx), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $64, %rsi
    add     $64, %rdx
    dec     %rcx
    jne     .Lloop8

.Lscalar:
    test    %rdi, %rdi
    je      .Lreduce

    .p2align 4
.Lloop1:
    vmovsd  (%rsi), %xmm4
    vmulsd  (%rdx), %xmm4, %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jne     .Lloop1

.Lreduce:
    /* Reduce the four vector accumulators. Note: the scalar tail sum sits in
       the low lane of xmm3, so it must be added last, after xmm3's own
       vector lanes have been reduced. */
    vextractf128 $1, %ymm0, %xmm4
    vextractf128 $1, %ymm1, %xmm5
    vextractf128 $1, %ymm2, %xmm6
    vextractf128 $1, %ymm3, %xmm7

    vaddpd  %xmm4, %xmm0, %xmm0
    vaddpd  %xmm5, %xmm1, %xmm1
    vaddpd  %xmm6, %xmm2, %xmm2
    vaddpd  %xmm7, %xmm3, %xmm3

    vaddpd  %xmm1, %xmm0, %xmm0          /* xmm0 = [s0, s1] */
    vaddpd  %xmm3, %xmm2, %xmm2          /* xmm2 = [s2, s3] */
    vaddpd  %xmm2, %xmm0, %xmm0          /* xmm0 = [s0+s2, s1+s3] */

    /* Horizontal sum of the two lanes plus the scalar tail total. */
    vunpckhpd %xmm0, %xmm0, %xmm1        /* xmm1 lane0 = xmm0 lane1 */
    vaddsd  %xmm1, %xmm0, %xmm0          /* (s0+s2) + (s1+s3) */
    vaddsd  %xmm3, %xmm0, %xmm0          /* + scalar tail sum */

    vzeroupper
    ret

    .size dot, .-dot
