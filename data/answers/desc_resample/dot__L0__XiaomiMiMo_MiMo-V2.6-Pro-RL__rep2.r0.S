/*  double dot(long n, const double *x, const double *y);
 *
 *  System V AMD64:  n -> %rdi, x -> %rsi, y -> %rdx, result -> %xmm0
 *
 *  Vectorised with 256-bit AVX (AVX2-era encoding), 4 accumulators to break
 *  the floating-point dependency chain, followed by an in-order scalar
 *  clean-up of the last < 4 elements.
 */

    .text
    .globl  dot
    .type   dot, @function
    .p2align 4
dot:
    movq    %rsi, %r8               /* r8 = x                       */
    movq    %rdx, %r9               /* r9 = y                       */
    movq    %rdi, %rcx              /* rcx = n (kept for the tail)  */
    xorl    %eax, %eax              /* rax = i = 0                  */

    vxorpd  %ymm0, %ymm0, %ymm0     /* 4 independent accumulators   */
    vxorpd  %ymm1, %ymm1, %ymm1
    vxorpd  %ymm2, %ymm2, %ymm2
    vxorpd  %ymm3, %ymm3, %ymm3

    movq    %rcx, %r10
    andq    $-16, %r10              /* r10 = n & ~15 : 16-wide part */
    jz      .Lenter4                /* (andq sets ZF)               */

    .p2align 4
.Lloop16:                           /* 16 doubles per iteration     */
    vmovupd   0(%r8,%rax,8), %ymm4
    vmovupd  32(%r8,%rax,8), %ymm5
    vmovupd  64(%r8,%rax,8), %ymm6
    vmovupd  96(%r8,%rax,8), %ymm7

    vmulpd   0(%r9,%rax,8), %ymm4, %ymm4
    vmulpd  32(%r9,%rax,8), %ymm5, %ymm5
    vmulpd  64(%r9,%rax,8), %ymm6, %ymm6
    vmulpd  96(%r9,%rax,8), %ymm7, %ymm7

    vaddpd  %ymm4, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm1, %ymm1
    vaddpd  %ymm6, %ymm2, %ymm2
    vaddpd  %ymm7, %ymm3, %ymm3

    addq    $16, %rax
    cmpq    %r10, %rax
    jb      .Lloop16

.Lenter4:
    movq    %rcx, %r10
    andq    $-4, %r10               /* r10 = n & ~3 : 4-wide part   */
    cmpq    %r10, %rax
    jae     .Lreduce

    .p2align 4
.Lloop4:                            /* 4 doubles per iteration      */
    vmovupd (%r8,%rax,8), %ymm4
    vmulpd  (%r9,%rax,8), %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    addq    $4, %rax
    cmpq    %r10, %rax
    jb      .Lloop4

.Lreduce:                           /* horizontal sum of accumulators */
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    vextractf128 $1, %ymm0, %xmm1   /* xmm1 = [a2,a3]                */
    vaddpd  %xmm1, %xmm0, %xmm0     /* xmm0 = [a0+a2, a1+a3]         */
    vpermilpd $1, %xmm0, %xmm1      /* xmm1 = [a1+a3, a0+a2]         */
    vaddsd  %xmm1, %xmm0, %xmm0     /* scalar sum of all 4 lanes     */

    cmpq    %rcx, %rax              /* any element left?             */
    jae     .Ldone

    .p2align 4
.Ltail:                             /* 0..3 remaining, in order      */
    vmovsd  (%r8,%rax,8), %xmm1
    vmulsd  (%r9,%rax,8), %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rax
    cmpq    %rcx, %rax
    jb      .Ltail

.Ldone:
    vzeroupper                      /* avoid AVX/SSE transition costs */
    ret

    .size   dot, .-dot

    .section .note.GNU-stack,"",@progbits
