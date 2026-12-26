/* nrm2: double nrm2(long n, const double *x)
 *   returns sqrt(sum_{i=0}^{n-1} x[i]*x[i])
 *
 * SysV AMD64:  rdi = n, rsi = x, result in xmm0
 * Uses AVX/AVX2 only (no AVX-512, no FMA).
 */

    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    /* four independent vector accumulators */
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1
    vxorpd  %xmm2, %xmm2, %xmm2
    vxorpd  %xmm3, %xmm3, %xmm3

    movq    %rdi, %rdx              /* rdx = remaining count */
    xorl    %eax, %eax              /* rax = index */

    cmpq    $16, %rdx
    jl      .Lcheck4

    .p2align 4
.Lloop16:
    vmovupd   (%rsi,%rax,8), %ymm4
    vmovupd 32(%rsi,%rax,8), %ymm5
    vmovupd 64(%rsi,%rax,8), %ymm6
    vmovupd 96(%rsi,%rax,8), %ymm7

    vmulpd  %ymm4, %ymm4, %ymm4
    vmulpd  %ymm5, %ymm5, %ymm5
    vmulpd  %ymm6, %ymm6, %ymm6
    vmulpd  %ymm7, %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $16, %rax
    subq    $16, %rdx
    cmpq    $16, %rdx
    jge     .Lloop16

.Lcheck4:
    cmpq    $4, %rdx
    jl      .Lreduce

    .p2align 4
.Lloop4:
    vmovupd (%rsi,%rax,8), %ymm4
    vmulpd  %ymm4, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    subq    $4, %rdx
    cmpq    $4, %rdx
    jge     .Lloop4

.Lreduce:
    /* combine the four accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    /* horizontal sum of the 4 lanes */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    /* remaining 0..3 elements, scalar */
    testq   %rdx, %rdx
    je      .Ldone

    .p2align 4
.Ltail:
    vmovsd  (%rsi,%rax,8), %xmm4
    vmulsd  %xmm4, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm0, %xmm0
    addq    $1, %rax
    subq    $1, %rdx
    jne     .Ltail

.Ldone:
    vsqrtsd %xmm0, %xmm0, %xmm0
    vzeroupper
    ret

    .size   nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
