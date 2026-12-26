/* nrm2: double nrm2(long n, const double *x)
 *
 * Returns the Euclidean norm sqrt(sum_{i=0}^{n-1} x[i]^2).
 *
 * Arguments:   rdi = n, rsi = x
 * Result:      xmm0
 */
    .text
    .globl  nrm2
    .type   nrm2, @function
nrm2:
    vxorpd  %ymm0, %ymm0, %ymm0      /* ymm0 = accumulator of squares = 0 */
    movq    %rdi, %rax
    andq    $-4, %rax                /* rax = n & -4 (vector loop bound) */
    xorl    %ecx, %ecx               /* rcx = i = 0 */

    /* Vector loop: process 4 doubles per iteration while i < (n & -4) */
.Lvec:
    cmpq    %rax, %rcx
    jae     .Lreduce
    vmovupd (%rsi,%rcx,8), %ymm1     /* load x[i..i+3] (unaligned OK) */
    vmulpd  %ymm1, %ymm1, %ymm1      /* square each lane */
    vaddpd  %ymm1, %ymm0, %ymm0      /* accumulate */
    addq    $4, %rcx
    jmp     .Lvec

    /* Reduce the four lanes of ymm0 into the low lane of xmm0 */
.Lreduce:
    vextractf128 $1, %ymm0, %xmm1    /* xmm1 = upper two lanes */
    vaddpd  %xmm1, %xmm0, %xmm0      /* fold upper half into lower half */
    vunpckhpd %xmm0, %xmm0, %xmm1    /* xmm1.lo = xmm0.hi */
    vaddsd  %xmm1, %xmm0, %xmm0      /* xmm0.lo = total sum */

    /* Scalar tail loop: process remaining elements while i < n */
.Lscalar:
    cmpq    %rdi, %rcx
    jae     .Lsqrt
    vmovsd  (%rsi,%rcx,8), %xmm1     /* load x[i] */
    vmulsd  %xmm1, %xmm1, %xmm1      /* square it */
    vaddsd  %xmm1, %xmm0, %xmm0      /* accumulate */
    incq    %rcx
    jmp     .Lscalar

.Lsqrt:
    vsqrtsd %xmm0, %xmm0, %xmm0      /* result = sqrt(sum of squares) */
    vzeroupper
    ret
    .size   nrm2, .-nrm2

    .section .note.GNU-stack,"",@progbits
