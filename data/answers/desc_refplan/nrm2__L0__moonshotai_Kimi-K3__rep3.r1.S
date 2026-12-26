/* nrm2: returns sqrt(sum_{i=0}^{n-1} x[i]*x[i])
 * System V: n in rdi, x in rsi, result in xmm0.
 */
    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0     /* vector accumulator = 0 */
    movq    %rdi, %rax
    andq    $-4, %rax               /* rax = n & ~3 (vector element count) */
    xorl    %ecx, %ecx              /* i = 0 */
    cmpq    %rax, %rcx
    jae     .Lreduce                /* fewer than 4 elements: skip vector loop */

.Lvector:
    vmovupd (%rsi,%rcx,8), %ymm1    /* load x[i..i+3] */
    vmulpd  %ymm1, %ymm1, %ymm1     /* square each lane */
    vaddpd  %ymm1, %ymm0, %ymm0     /* accumulate */
    addq    $4, %rcx
    cmpq    %rax, %rcx
    jb      .Lvector

.Lreduce:
    vextractf128 $1, %ymm0, %xmm1   /* high 128 bits into xmm1 */
    vaddpd  %xmm1, %xmm0, %xmm0     /* add onto low 128 bits */
    vunpckhpd %xmm0, %xmm0, %xmm1   /* xmm1 low lane = xmm0 high lane */
    vaddsd  %xmm1, %xmm0, %xmm0     /* low lane = sum of both lanes */

    cmpq    %rdi, %rcx
    jae     .Lsqrt
.Lscalar:                           /* tail: i from here to n-1 */
    vmovsd  (%rsi,%rcx,8), %xmm1    /* load x[i] */
    vmulsd  %xmm1, %xmm1, %xmm1     /* x[i]*x[i] */
    vaddsd  %xmm1, %xmm0, %xmm0     /* accumulate into low lane */
    addq    $1, %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0     /* sqrt of the total */
    vzeroupper
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
