/* call-id: 856793 */
/*
 * double nrm2(long n, const double *x);
 *
 * Returns the Euclidean norm  ||x||_2 = sqrt(x[0]^2 + ... + x[n-1]^2).
 *
 * System V AMD64 calling convention:
 *   arg 1 (n) -> %rdi   (64-bit, n >= 1)
 *   arg 2 (x) -> %rsi
 *   result    -> %xmm0
 *
 * Strategy:
 *   - main loop: 16 doubles per iteration (4 x ymm loads) with four
 *     independent accumulators (%ymm0..%ymm3) to hide add latency.
 *   - everything the loop does not cover (n % 16, i.e. 0..15 elements)
 *     is added by a plain scalar loop -- no over-reads beyond the array.
 *   - horizontal reduction of the 4 accumulators, then final sqrtsd.
 *   - no function calls, no AVX-512 (AVX only).
 */

    .text
    .p2align 4
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    /* zero the four vector accumulators */
    vpxor   %ymm0, %ymm0, %ymm0
    vpxor   %ymm1, %ymm1, %ymm1
    vpxor   %ymm2, %ymm2, %ymm2
    vpxor   %ymm3, %ymm3, %ymm3

    /* %rax = n / 16 (full 16-double blocks), %rdi = n % 16 (0 .. 15) */
    mov     %rdi, %rax
    and     $15,  %rdi
    shr     $4,   %rax

    test    %rax, %rax
    je      .Lreduce              /* no full blocks: accumulators are 0,
                                     everything else goes scalar below */

    /* ---------- main loop: 16 doubles per iteration ---------- */
.Lloop16:
    vmovupd   0(%rsi), %ymm4
    vmovupd  32(%rsi), %ymm5
    vmovupd  64(%rsi), %ymm6
    vmovupd  96(%rsi), %ymm7
    vmulpd   %ymm4, %ymm4, %ymm4
    vmulpd   %ymm5, %ymm5, %ymm5
    vmulpd   %ymm6, %ymm6, %ymm6
    vmulpd   %ymm7, %ymm7, %ymm7
    vaddpd   %ymm4, %ymm0, %ymm0
    vaddpd   %ymm5, %ymm1, %ymm1
    vaddpd   %ymm6, %ymm2, %ymm2
    vaddpd   %ymm7, %ymm3, %ymm3
    add      $128, %rsi           /* 16 doubles = 128 bytes            */
    dec      %rax
    jne      .Lloop16

    /* ---------- horizontal reduction of the 4 accumulators ---------- */
.Lreduce:
    vaddpd        %ymm1, %ymm0, %ymm0
    vaddpd        %ymm3, %ymm2, %ymm2
    vaddpd        %ymm2, %ymm0, %ymm0   /* ymm0 = 4 per-lane sums        */
    vextractf128  $1, %ymm0, %xmm1
    vaddpd        %xmm1, %xmm0, %xmm0   /* xmm0 = [e0, e1], e0+e1 = sum  */
    vhaddpd       %xmm0, %xmm0, %xmm0   /* low lane  = total sum         */

    /* ---------- scalar tail: remaining n % 16 elements (0..15) ----- */
.Ltail_scalar:
    test    %rdi, %rdi
    je      .Ldone
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $8, %rsi
    dec     %rdi
    jne     .Ltail_scalar

.Ldone:
    sqrtsd  %xmm0, %xmm0
    vzeroupper
    ret
    .size   nrm2, .-nrm2
