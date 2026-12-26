/*
 * dot.S — dot product for x86-64 Linux (System V ABI), GNU assembler, AT&T syntax.
 *
 * double dot(long n, const double *x, const double *y);
 *
 * Uses AVX (256-bit) for the bulk of the work with four vector accumulators,
 * an 8-wide AVX middle loop, and a scalar tail loop kept in a separate
 * register from the vector accumulators. x and y are treated as unaligned
 * (no alignment assumption). n is a runtime value (n >= 1).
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
    vxorps  %ymm3, %ymm3, %ymm3          /* acc3 */
    vxorpd  %xmm5, %xmm5, %xmm5          /* scalar tail accumulator */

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
    /* Note: %ymm5 was used as scratch above, so re-zero the scalar acc. */
    vxorpd  %xmm5, %xmm5, %xmm5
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
    vaddsd  %xmm4, %xmm5, %xmm5          /* scalar tail sum in %xmm5 */
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jne     .Lloop1

.Lreduce:
    /* Reduce the four vector accumulators. %xmm5 holds the scalar tail
       total and is added at the very end, exactly once. */
    vextractf128 $1, %ymm0, %xmm4
    vextractf128 $1, %ymm1, %xmm6
    vextractf128 $1, %ymm2, %xmm7
    vextractf128 $1, %ymm3, %xmm2        /* reuse %xmm2 as scratch */

    vaddpd  %xmm4, %xmm0, %xmm0          /* xmm0 = [a0(+a2), a1(+a3)] */
    vaddpd  %xmm6, %xmm1, %xmm1          /* xmm1 = b pairs summed */
    vaddpd  %xmm7, %ymm2low? later */ 
    .p2align 4
    /* (placeholder removed — see corrected sequence below) */
