.section .text
.global popcount
.type popcount, @function
.align 32
popcount:
    /* Arguments per System V AMD64 ABI:
     *   RDI = n          (long)
     *   RSI = a          (const unsigned long *)
     *   RDX = counts     (long *)
     */

    /* Quick return for n <= 0 (though n >= 1 per spec) */
    testq   %rdi, %rdi
    jle     .Lreturn

    /* Save callee-saved registers we will use */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %r15        /* r15 = n */
    movq    %rsi, %r13        /* r13 = a (source pointer) */
    movq    %rdx, %r14        /* r14 = counts (dest pointer) */

    /* Process 4 elements at a time with AVX2 (256-bit = 4 x 64-bit) */
    cmpq    $4, %r15
    jl      .Lscalar_loop

    /* Constants for parallel bit count (SWAR algorithm) broadcast to YMM registers */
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

    /* Zero register for vpsadbw horizontal sum */
    vpxor   %ymm12, %ymm12, %ymm12

    /* Process vectors while at least 4 elements remain */
    movq    %r15, %r12
    shrq    $2, %r12          /* r12 = n / 4 (vector iterations) */
    testq   %r12, %r12
    je      .Lscalar_remainder

.Lvector_loop:
    /* Load 4 x 64-bit values */
    vmovdqu (%r13), %ymm0
    addq    $32, %r13

    /* Parallel bit count using SWAR algorithm:
     * Step 1: v = v - ((v >> 1) & 0x5555...);
     * Step 2: v = (v & 0x3333...) + ((v >> 2) & 0x3333...);
     * Step 3: v = (v + (v >> 4)) & 0x0F0F...;
     * Step 4: Horizontal sum of bytes in each 64-bit lane using vpsadbw vs zero.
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

    /* Step 4: Sum bytes in each 64-bit lane.
     * vpsadbw computes sum(|byte_i - 0|) = sum(byte_i) for each 64-bit lane.
     * Result is two 64-bit sums per 128-bit lane (low 64 bits and high 64 bits of the 128-bit lane).
     * Since our 64-bit data lanes align with 128-bit lanes (lanes 0,1 in low 128; 2,3 in high 128),
     * the low 64 bits of each 128-bit result contain the correct popcount for that 64-bit element.
     */
    vpsadbw %ymm12, %ymm0, %ymm0

    /* Store 4 x 64-bit results */
    vmovdqu %ymm0, (%r14)
    addq    $32, %r14

    decq    %r12
    jne     .Lvector_loop

.Lscalar_remainder:
    /* Process remaining 0-3 elements */
    andq    $3, %r15          /* r15 = n % 4 */
    testq   %r15, %r15
    je      .Ldone

.Lscalar_loop:
    movq    (%r13), %rax
    addq    $8, %r13

    /* Use POPCNT instruction for scalar (available on Nehalem+) */
    popcnt  %rax, %rbx
    movq    %rbx, (%r14)
    addq    $8, %r14

    decq    %r15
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
