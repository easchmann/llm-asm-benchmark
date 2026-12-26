/* prefix_sum.S - AVX2 implementation of inclusive prefix sum */
/* void prefix_sum(long n, const long *a, long *out); */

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
     *   YMM1 = temporary for shifted vector
     *   YMM2 = constant zero vector
     *   YMM3 = broadcast accumulator
     *   XMM1, XMM2, XMM3 = temporaries for lane operations
     */

    /* Initialize accumulator to 0 */
    xorq    %r8, %r8

    /* Create zero vector in YMM2 */
    vpxor   %ymm2, %ymm2, %ymm2

    /* Vector loop: process 4 elements per iteration (n/4) */
    movq    %rdi, %rcx
    shrq    $2, %rcx                /* RCX = n >> 2 */
    testq   %rcx, %rcx
    jz      .Lscalar_loop           /* skip vector loop if n < 4 */

.Lvector_loop:
    /* Load 4 elements (32 bytes) */
    vmovdqu (%rsi), %ymm0

    /* Intra-vector inclusive scan (4 elements) */
    vmovdqa %ymm0, %ymm1
    vpalignr $8, %ymm0, %ymm2, %ymm1   /* ymm1 = ymm0 shifted left 8 bytes per lane (zero fill) */
    vpaddq  %ymm1, %ymm0, %ymm0        /* ymm0 = inclusive scan per 128-bit lane */

    /* Propagate sum from low lane to high lane */
    vextracti128 $0, %ymm0, %xmm1      /* xmm1 = low lane [sum1, sum0] where sum0=a0, sum1=a0+a1 */
    vpunpckhqdq %xmm1, %xmm1, %xmm3    /* xmm3 = [sum1, sum1] broadcast high 64 bits (sum1) */
    vextracti128 $1, %ymm0, %xmm2      /* xmm2 = high lane [sum3, sum2] where sum2=a2, sum3=a2+a3 */
    vpaddq  %xmm3, %xmm2, %xmm2        /* xmm2 = [sum1+sum3, sum1+sum2] = [total, sum1+sum2] */
    vinserti128 $1, %xmm2, %ymm0, %ymm0 /* merge high lane back */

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
