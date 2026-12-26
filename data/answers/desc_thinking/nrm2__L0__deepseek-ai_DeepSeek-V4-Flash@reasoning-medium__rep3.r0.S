/* nrm2.S - compute Euclidean norm of a double vector.
   double nrm2(long n, const double *x) */

    .text
    .globl nrm2
    .type nrm2, @function

nrm2:
    /* Save input, compute loop counts */
    movq    %rdi, %r8              # r8 = n
    movq    %rdi, %r9              # r9 = n
    andl    $15, %r8d              # r8d = n % 16
    andl    $3, %r9d               # r9d = n % 4
    movq    %rdi, %rax
    shrq    $4, %rax               # rax = n / 16

    /* Initialize four accumulators (each holds 4 doubles) */
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    /* Main loop: process 16 doubles per iteration */
    testq   %rax, %rax
    je      .Lskip16

.Lloop16:
    vmovupd 0(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0

    vmovupd 32(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1

    vmovupd 64(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm2, %ymm2

    vmovupd 96(%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3

    addq    $128, %rsi
    decq    %rax
    jg      .Lloop16

    /* Combine the four accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

.Lskip16:
    /* Process remaining 4‑element chunks (n%16)/4 */
    movl    %r8d, %ecx
    shrl    $2, %ecx               # ecx = (n%16) / 4
    testl   %ecx, %ecx
    je      .Lafter4

.Lloop4:
    vmovupd (%rsi), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $32, %rsi
    decl    %ecx
    jg      .Lloop4

.Lafter4:
    /* Reduce accumulator from YMM to XMM */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # xmm0[0] = sum of the four lanes

    /* Handle scalar remainder (n%4) */
    testl   %r9d, %r9d
    je      .Lsqrts

.Lscalar_loop:
    vmovsd  (%rsi), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    addq    $8, %rsi
    decl    %r9d
    jg      .Lscalar_loop

.Lsqrts:
    vsqrtsd %xmm0, %xmm0, %xmm0   # sqrt(final sum)
    ret

    .size nrm2, .-nrm2
