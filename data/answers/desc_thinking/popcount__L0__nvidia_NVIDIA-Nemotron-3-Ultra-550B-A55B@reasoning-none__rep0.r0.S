#include <x86intrin.h>

/* popcount - compute population count for an array of 64-bit integers
 *
 * Arguments (System V AMD64 ABI):
 *   RDI = n          (long)
 *   RSI = a          (const unsigned long *)
 *   RDX = counts     (long *)
 *
 * The function computes the number of set bits (population count) for each
 * element in array 'a' and stores the results in 'counts'.
 */
.global popcount
.type popcount, @function
.align 32
popcount:
    /* Quick return for n <= 0 */
    testq   %rdi, %rdi
    jle     .Lreturn

    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        /* n */
    movq    %rsi, %r13        /* a */
    movq    %rdx, %r14        /* counts */

    /* Pointer to end of array for bounds checking */
    leaq    (%r13,%r15,8), %r12   /* end_a = a + n */

    /* Constants for parallel bit count (SWAR algorithm) */
    /* 0x5555555555555555 */
    movabsq $0x5555555555555555, %rax
    vmovq   %rax, %xmm15
    vpbroadcastq %xmm15, %ymm15

    /* 0x3333333333333333 */
    movabsq $0x3333333333333333, %rax
    vmovq   %rax, %xmm14
    vpbroadcastq %xmm14, %ymm14

    /* 0x0F0F0F0F0F0F0F0F */
    movabsq $0x0F0F0F0F0F0F0F0F, %rax
    vmovq   %rax, %xmm13
    vpbroadcastq %xmm13, %ymm13

    /* 0x0101010101010101 for final horizontal sum */
    movabsq $0x0101010101010101, %rax
    vmovq   %rax, %xmm12
    vpbroadcastq %xmm12, %ymm12

    /* Process 4 elements at a time with AVX2 (256-bit = 4 x 64-bit) */
    cmpq    $4, %r15
    jl      .Lscalar_loop

.Lvector_loop:
    /* Load 4 x 64-bit values */
    vmovdqu (%r13), %ymm0
    addq    $32, %r13

    /* Parallel bit count using SWAR algorithm:
     * Step 1: v = v - ((v >> 1) & 0x5555...);
     * Step 2: v = (v & 0x3333...) + ((v >> 2) & 0x3333...);
     * Step 3: v = (v + (v >> 4)) & 0x0F0F...;
     * Step 4: Horizontal sum with multiply by 0x0101...
     */

    /* Step 1: v - ((v >> 1) & mask1) */
    vpsrlq  $1, %ymm0, %ymm1
    vpand   %ymm15, %ymm1, %ymm1
    vpsubq  %ymm1, %ymm0, %ymm0

    /* Step 2: (v & mask2) + ((v >> 2) & mask2) */
    vpsrlq  $2, %ymm0, %ymm1
    vpand   %ymm14, %ymm0, %ymm0
    vpand   %ymm14, %ymm1, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0

    /* Step 3: (v + (v >> 4)) & mask3 */
    vpsrlq  $4, %ymm0, %ymm1
    vpaddq  %ymm1, %ymm0, %ymm0
    vpand   %ymm13, %ymm0, %ymm0

    /* Step 4: Multiply by 0x0101... to sum bytes, then shift right 56 */
    vpmullq %ymm12, %ymm0, %ymm0
    vpsrlq  $56, %ymm0, %ymm0

    /* Store 4 x 64-bit results */
    vmovdqu %ymm0, (%r14)
    addq    $32, %r14

    /* Check if we have at least 4 more elements */
    cmpq    %r13, %r12
    jae     .Lvector_loop

    /* Process remaining 1-3 elements with scalar code */
    subq    %r13, %r12        /* remaining elements */
    cmpq    $0, %r12
    je      .Ldone

.Lscalar_loop:
    movq    (%r13), %rax
    addq    $8, %r13

    /* Use POPCNT instruction for scalar (available on Nehalem+) */
    popcnt  %rax, %rbx
    movq    %rbx, (%r14)
    addq    $8, %r14

    decq    %r12
    jne     .Lscalar_loop

.Ldone:
    /* Restore callee-saved registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx

.Lreturn:
    vzeroupper
    ret

.size popcount, .-popcount
