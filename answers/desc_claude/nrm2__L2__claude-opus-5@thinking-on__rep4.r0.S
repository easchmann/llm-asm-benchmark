    .text
    .globl  nrm2
    .type   nrm2, @function

/* double nrm2(long n, const double *x)
 *   n  -> %rdi
 *   x  -> %rsi
 *   result -> %xmm0
 *
 * Computes sqrt( sum_i x[i]*x[i] ).
 */
nrm2:
    vxorpd  %xmm0, %xmm0, %xmm0          /* accumulator 0 */
    vxorpd  %xmm1, %xmm1, %xmm1          /* accumulator 1 */
    vxorpd  %xmm2, %xmm2, %xmm2          /* accumulator 2 */
    vxorpd  %xmm3, %xmm3, %xmm3          /* accumulator 3 */
    vxorpd  %xmm8, %xmm8, %xmm8          /* scalar tail accumulator */

    movq    %rdi, %rcx                   /* remaining elements */
    testq   %rcx, %rcx
    jle     .Lreduce

    cmpq    $16, %rcx
    jl      .Lcheck4

/* ---- main loop: 16 doubles (128 bytes) per iteration ---- */
    .align  16
.Lloop16:
    vmovupd   0(%rsi), %ymm4
    vmovupd  32(%rsi), %ymm5
    vmovupd  64(%rsi), %ymm6
    vmovupd  96(%rsi), %ymm7

    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $128, %rsi
    subq    $16, %rcx
    cmpq    $16, %rcx
    jge     .Lloop16

/* ---- 4 doubles at a time ---- */
.Lcheck4:
    cmpq    $4, %rcx
    jl      .Lcheck1
    .align  16
.Lloop4:
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    subq    $4, %rcx
    cmpq    $4, %rcx
    jge     .Lloop4

/* ---- scalar remainder ---- */
.Lcheck1:
    testq   %rcx, %rcx
    jle     .Lreduce
    .align  16
.Lloop1:
    vmovsd  (%rsi), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm8, %xmm8
    addq    $8, %rsi
    decq    %rcx
    jnz     .Lloop1

/* ---- horizontal reduction ---- */
.Lreduce:
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0          /* [a0+a2, a1+a3] */
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    vaddsd  %xmm8, %xmm0, %xmm0

    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
