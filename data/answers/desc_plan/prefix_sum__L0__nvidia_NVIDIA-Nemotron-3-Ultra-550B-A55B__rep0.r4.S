/* prefix_sum.S - SSE2 (128-bit) implementation of inclusive prefix sum */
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
     *   RAX = temporary (not strictly needed)
     *   XMM0 = vector load / result
     *   XMM1 = temporary for shifted vector
     *   XMM3 = broadcasted accumulator
     */

    /* Initialize accumulator to 0 */
    xorq    %r8, %r8

    /* Vector loop: process 2 elements per iteration (n/2) */
    movq    %rdi, %rcx
    shrq    $1, %rcx                /* RCX = n >> 1 */
    testq   %rcx, %rcx
    jz      .Lscalar_setup          /* skip vector loop if n < 2 */

.Lvector_loop:
    /* Load 2 elements (16 bytes) */
    movdqu  (%rsi), %xmm0

    /* Intra-vector inclusive scan (2 elements) */
    movdqa  %xmm0, %xmm1
    psrldq  $8, %xmm1               /* shift right 1 element (8 bytes), zero fill */
    paddq   %xmm1, %xmm0            /* xmm0 = [a0, a0+a1] */

    /* Add accumulated sum from previous chunks */
    movq    %r8, %xmm3              /* move accumulator to low 64 bits of xmm3 */
    punpcklqdq %xmm3, %xmm3         /* duplicate low 64 bits to high 64 bits */
    paddq   %xmm3, %xmm0            /* add broadcasted accumulator */

    /* Store 2 results */
    movdqu  %xmm0, (%rdx)

    /* Update scalar accumulator to last element of XMM0 (element 1) */
    psrldq  $8, %xmm0               /* shift right 8 bytes -> low 64 = element 1 */
    movq    %xmm0, %r8              /* new accumulator */

    /* Advance pointers by 16 bytes (2 elements) */
    addq    $16, %rsi
    addq    $16, %rdx

    decq    %rcx
    jnz     .Lvector_loop

/* Scalar loop setup: process remaining 0-1 element */
.Lscalar_setup:
    movq    %rdi, %rcx
    andq    $1, %rcx                /* RCX = n & 1 */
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
