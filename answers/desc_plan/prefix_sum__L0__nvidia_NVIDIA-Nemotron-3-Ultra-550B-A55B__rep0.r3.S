/* prefix_sum.S - AVX2 (256-bit) implementation of inclusive prefix sum */
/* void prefix_sum(long n, const long *a, long *out); */

.section .text
.balign 32
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* Registers:
     *   RDI = n (length) - preserved
     *   RSI = a (input array) - updated
     *   RDX = out (output array) - updated
     *   R8  = scalar accumulator (running sum)
     *   RCX = loop counter
     *   RAX = temporary for extract
     *   YMM0 = vector load / result
     *   YMM1 = temporary for shifted vector
     *   YMM2 = constant zero vector
     *   YMM3 = broadcasted accumulator
     */

    /* Initialize accumulator to 0 */
    xorq    %r8, %r8

    /* Create zero vector */
    vpxor   %ymm2, %ymm2, %ymm2

    /* Vector loop: process 4 elements per iteration (n/4) */
    movq    %rdi, %rcx
    shrq    $2, %rcx                /* RCX = n >> 2 */
    testq   %rcx, %rcx
    jz      .Lscalar_setup          /* skip vector loop if n < 4 */

.Lvector_loop:
    /* Load 4 elements (32 bytes) */
    vmovdqu (%rsi), %ymm0

    /* Intra-vector inclusive scan (4 elements) */
    vmovdqa %ymm0, %ymm1
    vpalignr $8, %ymm0, %ymm2, %ymm1    /* shift right 1 element (8 bytes), zero fill */
    vpaddq  %ymm1, %ymm0, %ymm0         /* ymm0 = [a0, a0+a1, a1+a2, a2+a3] */

    vpalignr $16, %ymm0, %ymm2, %ymm1   /* shift right 2 elements (16 bytes) */
    vpaddq  %ymm1, %ymm0, %ymm0         /* ymm0 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3] */

    /* Add accumulated sum from previous chunks */
    vpbroadcastq %r8, %ymm3             /* broadcast accumulator to all 4 lanes */
    vpaddq  %ymm3, %ymm0, %ymm0

    /* Store 4 results */
    vmovdqu %ymm0, (%rdx)

    /* Update scalar accumulator to last element of YMM0 (element 3) */
    vextracti128 $1, %ymm0, %xmm1       /* extract high 128 bits (elements 2 and 3) */
    vmovq   %xmm1, %rax                 /* low 64 bits of xmm1 = element 3 (total sum) */
    movq    %rax, %r8                   /* new accumulator */

    /* Advance pointers by 32 bytes (4 elements) */
    addq    $32, %rsi
    addq    $32, %rdx

    decq    %rcx
    jnz     .Lvector_loop

/* Scalar loop setup: process remaining 0-3 elements */
.Lscalar_setup:
    movq    %rdi, %rcx
    andq    $3, %rcx                /* RCX = n & 3 */
    testq   %rcx, %rcx
    jz      .Ldone

.Lscalar_loop:
    movq    (%rsi), %rax
    addq    %r8, %rax
    movq    %rax, (%rdx)
    movq    %rax, %r8               /* update accumulator */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
