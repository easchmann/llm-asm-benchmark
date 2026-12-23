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
    /* rdi = n, rsi = x */
    /* Preserve n in rdi, save x in rsi */
    
    /* rdx = n & ~3 */
    movq    %rdi, %rdx
    andq    $-4, %rdx           /* rdx = n & ~3 */
    
    xorl    %ecx, %ecx          /* i = 0 */
    vpxor   %ymm0, %ymm0, %ymm0 /* ymm0 = 0 (accumulator) */

    /* Vector loop: process 4 doubles at a time while i < rdx */
    /* rdx is the limit (multiple of 4) */
.Lvector_loop:
    cmpq    %rdx, %rcx
    jge     .Lscalar_start

    /* Load 4 doubles from x + i*8 */
    vmovupd (%rsi, %rcx, 8), %ymm1

    /* Square: ymm1 * ymm1 */
    vmulpd  %ymm1, %ymm1, %ymm1

    /* Add to accumulator */
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %rcx
    jmp     .Lvector_loop

.Lscalar_start:
    /* Reduce ymm0: sum all 4 lanes into low 64 bits of xmm0 */
    /* ymm0: [a0, a1, a2, a3] */
    
    /* Add upper 128 bits to lower 128 bits */
    vextractf128 $1, %ymm0, %xmm1
    vaddpd    %xmm1, %xmm0, %xmm0
    /* Now xmm0: [a0+a2, a1+a3] */
    
    /* Sum the two doubles in xmm0 */
    /* Use shuffle to swap halves then add */
    vshufpd $1, %xmm0, %xmm0, %xmm1   /* xmm1 = [a1+a3, a0+a2] */
    vaddsd  %xmm1, %xmm0, %xmm0       /* xmm0 = [a0+a1+a2+a3, ...] */

    /* Now xmm0 holds the sum of the vector-processed elements */

    /* Scalar loop for remaining elements: from i = rdx to n-1 */
    /* rcx is already at rdx (the first index not processed by vector loop) */
    /* n is in rdi */
.Lscalar_loop:
    cmpq    %rdi, %rcx
    jge     .Ldone

    /* Load x[i], square, add to xmm0 */
    vmovsd  (%rsi, %rcx, 8), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rcx
    jmp     .Lscalar_loop

.Ldone:
    /* Take square root of the sum */
    vsqrtsd %xmm0, %xmm0, %xmm0

    vzeroupper
    ret

    .size nrm2, .-nrm2
    .section .note.GNU-stack,"",@progbits
