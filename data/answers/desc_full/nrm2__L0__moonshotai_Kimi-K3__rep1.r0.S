/* nrm2: compute sqrt(sum_{i=0}^{n-1} x[i]*x[i])
 *
 * Prototype: double nrm2(long n, const double *x)
 *   rdi = n
 *   rsi = pointer to x
 *   result returned in xmm0
 *
 * No external calls; square root computed with vsqrtsd.
 * Uses AVX (256-bit) accumulation with 4 independent accumulators.
 */
    .text
    .p2align 4
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    /* zero four vector accumulators */
    vxorpd      %ymm0, %ymm0, %ymm0
    vxorpd      %ymm1, %ymm1, %ymm1
    vxorpd      %ymm2, %ymm2, %ymm2
    vxorpd      %ymm3, %ymm3, %ymm3

    xorl        %eax, %eax              /* i = 0 */

    /* main loop: 16 elements per iteration */
    movq        %rdi, %rcx
    andq        $-16, %rcx              /* rcx = n rounded down to multiple of 16 */
    je          .Lquad_setup            /* fewer than 16 elements */

    .p2align 4
.Lloop16:
    vmovupd     (%rsi,%rax,8), %ymm4
    vmovupd     32(%rsi,%rax,8), %ymm5
    vmovupd     64(%rsi,%rax,8), %ymm6
    vmovupd     96(%rsi,%rax,8), %ymm7
    vmulpd      %ymm4, %ymm4, %ymm4
    vmulpd      %ymm5, %ymm5, %ymm5
    vmulpd      %ymm6, %ymm6, %ymm6
    vmulpd      %ymm7, %ymm7, %ymm7
    vaddpd      %ymm4, %ymm0, %ymm0
    vaddpd      %ymm5, %ymm1, %ymm1
    vaddpd      %ymm6, %ymm2, %ymm2
    vaddpd      %ymm7, %ymm3, %ymm3
    addq        $16, %rax
    cmpq        %rcx, %rax
    jb          .Lloop16

    /* fold the four accumulators into ymm0 */
    vaddpd      %ymm1, %ymm0, %ymm0
    vaddpd      %ymm3, %ymm2, %ymm2
    vaddpd      %ymm2, %ymm0, %ymm0

.Lquad_setup:
    /* vector loop: 4 elements per iteration */
    movq        %rdi, %rdx
    andq        $-4, %rdx               /* rdx = n rounded down to multiple of 4 */
    cmpq        %rdx, %rax
    jae         .Ltail_setup            /* fewer than 4 elements remain */

    .p2align 4
.Lloop4:
    vmovupd     (%rsi,%rax,8), %ymm4
    vmulpd      %ymm4, %ymm4, %ymm4
    vaddpd      %ymm4, %ymm0, %ymm0
    addq        $4, %rax
    cmpq        %rdx, %rax
    jb          .Lloop4

.Ltail_setup:
    /* horizontal reduction of ymm0 into the low lane of xmm0 */
    vextractf128 $1, %ymm0, %xmm4
    vaddpd      %xmm4, %xmm0, %xmm0     /* low + high 128-bit halves */
    vunpckhpd   %xmm0, %xmm0, %xmm4
    vaddsd      %xmm4, %xmm0, %xmm0     /* scalar sum in xmm0 */

    /* scalar loop for the remaining n % 4 (or n % 16) elements */
    cmpq        %rdi, %rax
    jae         .Ldone

    .p2align 4
.Ltail:
    vmovsd      (%rsi,%rax,8), %xmm4
    vmulsd      %xmm4, %xmm4, %xmm4
    vaddsd      %xmm4, %xmm0, %xmm0
    addq        $1, %rax
    cmpq        %rdi, %rax
    jb          .Ltail

.Ldone:
    /* return sqrt(s) */
    vsqrtsd     %xmm0, %xmm0, %xmm0
    vzeroupper
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
