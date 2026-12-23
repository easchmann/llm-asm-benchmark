/*
 * dot.S — dot product for x86-64 Linux (System V ABI), GNU assembler, AT&T syntax.
 *
 * double dot(long n, const double *x, const double *y);
 *
 * Strategy:
 *   - Main loop processes 32 elements per iteration using four AVX
 *     256-bit accumulators (separate add chains to reduce latency).
 *   - A middle loop processes 8 elements per iteration with one AVX
 *     accumulator.
 *   - A scalar tail loop (0..7 elements) keeps its own accumulator
 *     register so that partial sums are not reordered beyond what is
 *     described above.
 *   - x and y are treated as unaligned (vmovupd), n is a runtime value
 *     (n >= 1). No calls, no AVX-512.
 *
 * Register usage:
 *   rdi = remaining count, rsi = x pointer, rdx = y pointer
 *   rax = 32-block counter, rcx = 8-chunk counter
 *   ymm0..ymm3 = vector accumulators, xmm6 = scalar tail accumulator
 *   ymm4/ymm5 = scratch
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
    vxorpd  %xmm6, %xmm6, %xmm6          /* scalar tail accumulator */

    movq    %rdi, %rax
    shr     $5, %rax                     /* number of 32-element blocks */
    je      .Lmid

    .p2align 4
.Lloop32:
    vmovupd   (%rsi), %ymm4
    vmulpd    (%rdx), %ymm4, %ymm4
    vaddpd    %ymm4, %ymm0, %ymm0

    vmovupd  32(%rsi), %ymm4
    vmulpd   32(%rdx), %ymm4, %ymm4
    vaddpd   %ymm4, %ymm1, %ymm1

    vmovupd  64(%rsi), %ymm4
    vmulpd   64(%rdx), %ymm4, %ymm4
    vaddpd   %ymm4, %ymm2, %ymm2

    vmovupd  96(%rsi), %ymm4
    vmulpd   96(%rdx), %ymm4, %ymm4
    vaddpd   %ymm4, %ymm3, %ymm3

    add     $128, %rsi
    add     $128, %rdx
    dec     %rax
    jne     .Lloop32

.Lmid:
    and     $31, %rdi                    /* remaining element count (0..31) */
    movq    %rdi, %rcx
    shr     $3, %rcx                     /* number of full 8-element chunks */
    and     $7, %rdi                     /* scalar leftover (0..7) */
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
    vaddsd  %xmm4, %xmm6, %xmm6          /* scalar tail sum in %xmm6 */
    add     $8, %rsi
    add     $8, %rdx
    dec     %rdi
    jne     .Lloop1

.Lreduce:
    /* Reduce the four vector accumulators into %xmm0.
       %xmm6 holds the scalar tail total and is added exactly once. */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd   %xmm4, %xmm0, %xmm0
    vextractf128 $1, %ymm1, %xmm4
    vaddpd   %xmm4, %xmm1, %xmm1
    vextractf128 $1, %ymm2, %xmm4
    vaddpd   %xmm4, %xmm2, %xmm2
    vextractf128 $1, %ymm3, %xmm4
    vaddpd   %xmm4, %xmm3, %xmm3

    vaddpd   %xmm1, %xmm0, %xmm0
    vaddpd   %xmm3, %xmm2, %xmm2
    vaddpd   %xmm2, %xmm0, %xmm0

    /* Horizontal sum of the two lanes of %xmm0. */
    movapd   %xmm0, %xmm4
    unpckhpd %xmm4, %xmm4                /* high lane into low position */
    addsd    %xmm4, %xmm0

    /* Add the scalar tail and return. */
    addsd    %xmm6, %xmm0

    vzeroupper
    ret

    .size dot, .-dot
