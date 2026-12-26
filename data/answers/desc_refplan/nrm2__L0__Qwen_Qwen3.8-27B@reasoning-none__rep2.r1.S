/*
 * double nrm2(long n, const double *x)
 *
 * Computes sqrt(sum_{i=0}^{n-1} x[i]*x[i])
 *
 * System V ABI:
 *   n in rdi, x in rsi
 *   result in xmm0
 */

    .text
    .globl nrm2
    .type nrm2, @function
nrm2:
    /* n in rdi, x in rsi */
    /* rcx = i (element index) */
    /* rax = n & ~3 (multiple of 4) */

    xorl    %ecx, %ecx          /* i = 0 */
    andq    $~3, %rax           /* rax = n & ~3 */
    vpxor   %ymm0, %ymm0, %ymm0 /* ymm0 = 0 (accumulator) */

    /* Vector loop: process 4 doubles at a time */
1:
    cmpq    %rax, %rcx
    jge     2f

    /* Load 4 doubles from x + i*8 */
    vmovupd (%rsi, %rcx, 8), %ymm1

    /* Square: ymm1 * ymm1 */
    vmulpd  %ymm1, %ymm1, %ymm1

    /* Add to accumulator */
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     1b

2:
    /* Reduce ymm0: sum all 4 lanes into low lane */
    /* ymm0: [a0, a1, a2, a3] */
    /* Add upper 128 bits to lower 128 bits */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    /* Now xmm0: [a0+a2, a1+a3] */
    /* Now sum these two: extract high 64 bits and add */
    vextractps $1, %xmm0, %xmm1
    vaddsd    %xmm1, %xmm0, %xmm0

    /* Now xmm0 holds the sum of the 4 vector-processed elements */

    /* Scalar loop for remaining elements (n % 4 of them) */
    /* i is currently rax (the multiple of 4). Process from rax to n-1. */
3:
    cmpq    %rdi, %rcx
    jge     4f

    /* Load x[i], square, add to xmm0 */
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     3b

4:
    /* Take square root */
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
