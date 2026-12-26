/* prefix_sum.S - AVX (128-bit) implementation of inclusive prefix sum */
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
     *   XMM0 = vector load / result
     *   XMM1 = temporary for shifted vector
     *   XMM2 = broadcast accumulator
     */

    /* Initialize accumulator to 0 */
    xorq    %r8, %r8

    /* Vector loop: process 2 elements per iteration (n/2) */
    movq    %rdi, %rcx
    shrq    $1, %rcx                /* RCX = n >> 1 */
    testq   %rcx, %rcx
    jz      .Lscalar_loop           /* skip vector loop if n < 2 */

.Lvector_loop:
    /* Load 2 elements (16 bytes) */
    vmovdqu (%rsi), %xmm0

    /* Intra-vector inclusive scan (2 elements) */
    vmovdqa %xmm0, %xmm1
    vpsrldq $8, %xmm1, %xmm1        /* shift right by 8 bytes (one element), zero fill */
    vpaddq  %xmm1, %xmm0, %xmm0     /* xmm0 = [a0, a0+a1] */

    /* Add accumulated sum from previous chunks */
    vmovq   %r8, %xmm2              /* move accumulator to xmm2 low 64 bits */
    vpunpcklqdq %xmm2, %xmm2, %xmm2 /* broadcast accumulator to both 64-bit lanes */
    vpaddq  %xmm2, %xmm0, %xmm0

    /* Store 2 results */
    vmovdqu %xmm0, (%rdx)

    /* Update scalar accumulator to last element of XMM0 (element 1) */
    vpextrq $1, %xmm0, %rax         /* extract high 64 bits */
    movq    %rax, %r8               /* new accumulator */

    /* Advance pointers by 16 bytes (2 elements) */
    addq    $16, %rsi
    addq    $16, %rdx

    decq    %rcx
    jnz     .Lvector_loop

/* Scalar loop: process remaining 0-1 element */
.Lscalar_loop:
    movq    %rdi, %rcx
    andq    $1, %rcx                /* RCX = n & 1 */
    jz      .Ldone

.Lscalar_loop_body:
    movq    (%rsi), %rax
    addq    %r8, %rax
    movq    %rax, (%rdx)
    movq    %rax, %r8               /* update accumulator */
    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Lscalar_loop_body

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
