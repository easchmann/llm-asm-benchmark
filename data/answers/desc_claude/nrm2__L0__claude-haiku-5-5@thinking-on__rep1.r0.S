/* nrm2: returns sqrt(sum of x[i]*x[i]) for i in [0, n)
 * void-free SysV ABI: rdi = n, rsi = x, result in xmm0.
 * Uses AVX (VEX-encoded SSE2/AVX ops only); no FMA, no AVX-512, no calls.
 */

    .text
    .globl nrm2
    .type  nrm2, @function

nrm2:
    /* Four 256-bit accumulators (16 partial sums) */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3
    vxorpd  %ymm4, %ymm4, %ymm4

    xorl    %eax, %eax              /* i = 0 */
    movq    %rdi, %rdx
    andq    $-16, %rdx              /* rdx = n rounded down to multiple of 16 */
    testq   %rdx, %rdx
    jz      .Lreduce

.Lvec16:
    vmovupd   (%rsi,%rax,8), %ymm5
    vmovupd 32(%rsi,%rax,8), %ymm6
    vmovupd 64(%rsi,%rax,8), %ymm7
    vmovupd 96(%rsi,%rax,8), %ymm8
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7
    vmulpd  %ymm8, %ymm8, %ymm8
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3
    vaddpd  %ymm8, %ymm4, %ymm4
    addq    $16, %rax
    cmpq    %rdx, %rax
    jb      .Lvec16

.Lreduce:
    /* Combine accumulators into xmm0 (lane-wise then horizontal) */
    vaddpd      %ymm2, %ymm1, %ymm1
    vaddpd      %ymm4, %ymm3, %ymm3
    vaddpd      %ymm3, %ymm1, %ymm1
    vextractf128 $1, %ymm1, %xmm2
    vaddpd      %xmm2, %xmm1, %xmm1     /* 2 lanes */
    vunpckhpd   %xmm1, %xmm1, %xmm2     /* high lane -> low */
    vaddsd      %xmm2, %xmm1, %xmm0     /* xmm0 = s */

    /* Scalar tail: remaining elements rax .. n-1 */
.Ltail:
    cmpq    %rdi, %rax
    jae     .Ldone
    vmovsd  (%rsi,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0
    incq    %rax
    jmp     .Ltail

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
