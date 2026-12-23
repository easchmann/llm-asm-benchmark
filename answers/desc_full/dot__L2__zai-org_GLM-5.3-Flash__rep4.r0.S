/* 
 * double dot(long n, const double *x, const double *y)
 * 
 * Computes the dot product of two double-precision vectors of length n.
 * System V AMD64 ABI: n in %rdi, x in %rsi, y in %rdx, result in %xmm0.
 *
 * Strategy: AVX vector loop (4 doubles per iteration), then a scalar
 * tail loop for the remainder (n % 4) elements, then horizontal sum.
 */

    .text
    .globl  dot
    .type   dot, @function

dot:
    /* Vector accumulator: ymm1 = 0 */
    vxorpd      %ymm1, %ymm1, %ymm1

    /* r8 = n & 3  (remainder count) */
    movq        %rdi, %r8
    andq        $3, %r8

    /* rcx = n >> 2  (number of 4-element blocks) */
    movq        %rdi, %rcx
    shrq        $2, %rcx
    testq       %rcx, %rcx
    je          .Lscalar_init

.Lvec_loop:
    vmovupd     (%rsi), %ymm2           /* load 4 doubles from x */
    vmulpd      (%rdx), %ymm2, %ymm2    /* multiply by 4 doubles from y */
    vaddpd      %ymm2, %ymm1, %ymm1     /* accumulate */
    addq        $32, %rsi
    addq        $32, %rdx
    decq        %rcx
    jne         .Lvec_loop

    /* Horizontal reduction of ymm1 into xmm0 */
    vextractf128 $1, %ymm1, %xmm2        /* high 128 bits */
    vaddpd      %xmm2, %xmm1, %xmm1     /* pairwise add */
    vunpckhpd   %xmm1, %xmm1, %xmm2     /* high double to low lane */
    vaddsd      %xmm2, %xmm1, %xmm0     /* final sum -> xmm0 */
    jmp         .Lscalar_check

.Lscalar_init:
    vxorpd      %xmm0, %xmm0, %xmm0

.Lscalar_check:
    testq       %r8, %r8
    je          .Ldone

.Lscalar_loop:
    vmovsd      (%rsi), %xmm2           /* load x[i] */
    vmulsd      (%rdx), %xmm2, %xmm2    /* x[i] * y[i] */
    vaddsd      %xmm2, %xmm0, %xmm0     /* accumulate */
    addq        $8, %rsi
    addq        $8, %rdx
    decq        %r8
    jne         .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size   dot, .-dot
