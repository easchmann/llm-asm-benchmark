    .text
    .globl  nrm2
    .type   nrm2, @function

/* double nrm2(long n, const double *x)
 *   n in %rdi, x in %rsi
 *   returns sqrt(sum_i x[i]^2) in %xmm0
 */
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0     /* partial sums accumulator */

    /* main loop: 4 doubles per iteration */
    movq    %rdi, %rcx
    shrq    $2, %rcx
    testq   %rcx, %rcx
    je      .Lreduce
    .p2align 4
.Lloop4:
    vmovupd (%rsi), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $32, %rsi
    decq    %rcx
    jne     .Lloop4

.Lreduce:
    /* horizontal sum of ymm0 into scalar xmm0 */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* tail: remaining 0..3 elements */
    andq    $3, %rdi
    je      .Lsqrt
    .p2align 4
.Ltail:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decq    %rdi
    jne     .Ltail

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
