/* call-id: 229398 */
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
 *   - main loop: 16 doubles per iteration (4 x ymm) with 4 independent
 *     accumulators to hide add latency, allow possible 32-wide unroll.
 *   - tail: one more 8-double vector block, then a scalar loop for the
 *     remaining 0..7 elements (no over-reads beyond the array).
 *   - horizontal reduction and final sqrtsd (no function calls).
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

    mov     %rdi, %rax              /* %rax = n                      */
    and     $15,  %rdi              /* %rdi = n % 16   (0 .. 15)     */
    shr     $4,   %rax              /* %rax = n / 16   (full blocks) */

    test    %rax, %rax
    je      .Ltail8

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
    add      $128, %rsi
    dec      %rax
    jne      .Lloop16

    /* ---------- tail: one 8-double vector block (if any) ---------- */
.Ltail8:
    cmp     $8, %rdi
    jb      .Lreduce
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $64, %rsi
    sub     $8,  %rdi

    /* ---------- horizontal reduction of the 4 accumulators ---------- */
.Lreduce:
    vaddpd        %ymm1, %ymm0, %ymm0
    vaddpd        %ymm3, %ymm2, %ymm2
    vaddpd        %ymm2, %ymm0, %ymm0
    vextractf128  $1, %ymm0, %xmm1
    vaddpd        %xmm1, %xmm0, %xmm0   /* %xmm0 = [q0, q1]          */
    vhaddpd       %xmm0, %xmm0, %xmm0   /* low lane  = q0 + q1       */

    /* ---------- scalar tail: remaining 0..7 elements ---------- */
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
    ret
    .size   nrm2, .-nrm2
