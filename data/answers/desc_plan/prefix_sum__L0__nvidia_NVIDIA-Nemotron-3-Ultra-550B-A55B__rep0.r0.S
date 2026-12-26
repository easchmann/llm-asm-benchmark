/* prefix_sum.S - AVX2 implementation of inclusive prefix sum */
/* void prefix_sum(long n, const long *a, long *out); */

#include <linux/version.h>

.section .text
.balign 32
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* Registers:
     *   RDI = n (length)
     *   RSI = a (input array)
     *   RDX = out (output array)
     *   R8  = scalar accumulator (running sum)
     *   RCX = loop counter
     *   RAX = temporary for extract
     *   YMM0 = vector load / result
     *   XMM1, XMM2, XMM3 = temporaries for lane scans
     *   XMM5 = constant zero vector
     *   YMM3 = broadcast accumulator
     */

    /* Initialize accumulator to 0 */
    xorq    %r8, %r8

    /* Create zero vector in XMM5 */
    vpxor   %xmm5, %xmm5, %xmm5

    /* Vector loop: process 4 elements per iteration (n/4) */
    movq    %rdi, %rcx
    shrq    $2, %rcx                /* RCX = n >> 2 */
    testq   %rcx, %rcx
    jz      .Lscalar_loop           /* skip vector loop if n < 4 */

.Lvector_loop:
    /* Load 4 elements (32 bytes) */
    vmovdqu (%rsi), %ymm0

    /* Split into two 128-bit lanes */
    vextracti128 $1, %ymm0, %xmm1   /* xmm1 = high lane [a3, a2] */
    vextracti128 $0, %ymm0, %xmm2   /* xmm2 = low lane  [a1, a0] */

    /* Inclusive scan on low lane (2 elements) -> result in xmm2 */
    vmovdqa %xmm2, %xmm3
    vpalignr $8, %xmm5, %xmm2, %xmm3   /* xmm3 = [0, a0] */
    vpaddq  %xmm3, %xmm2, %xmm2        /* xmm2 = [a0, a0+a1] */

    /* Inclusive scan on high lane (2 elements) -> result in xmm1 */
    vmovdqa %xmm1, %xmm3
    vpalignr $8, %xmm5, %xmm1, %xmm3   /* xmm3 = [0, a2] */
    vpaddq  %xmm3, %xmm1, %xmm1        /* xmm1 = [a2, a2+a3] */

    /* Broadcast sum of low lane (high 64 bits of xmm2) to both slots of xmm3 */
    vpermq  $0x15, %xmm2, %xmm3        /* xmm3 = [sum_low, sum_low] */

    /* Add low lane sum to high lane */
    vpaddq  %xmm3, %xmm1, %xmm1        /* xmm1 = [sum_low+a2, sum_low+a2+a3] */

    /* Combine lanes back into YMM0 */
    vinserti128 $0, %xmm2, %ymm0, %ymm0
    vinserti128 $1, %xmm1, %ymm0, %ymm0

    /* Add accumulated sum from previous chunks */
    vpbroadcastq %r8, %ymm3
    vpaddq  %ymm3, %ymm0, %ymm0

    /* Store 4 results */
    vmovdqu %ymm0, (%rdx)

    /* Update scalar accumulator to last element of YMM0 (element 3) */
    vextracti128 $1, %ymm0, %xmm1      /* high lane of result */
    vpextrq $1, %xmm1, %rax            /* extract high 64 bits (element 3) */
    movq    %rax, %r8                  /* new accumulator */

    /* Advance pointers */
    addq    $32, %rsi
    addq    $32, %rdx

    decq    %rcx
    jnz     .Lvector_loop

/* Scalar loop: process remaining 0-3 elements */
.Lscalar_loop:
    movq    %rdi, %rcx
    andq    $3, %rcx                   /* RCX = n & 3 */
    jz      .Ldone

.Lscalar_loop_body:
    movq    (%rsi), %rax
    addq    %r8, %rax
    movq    %rax, (%rdx)
    movq    %rax, %r8                  /* update accumulator */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop_body

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
