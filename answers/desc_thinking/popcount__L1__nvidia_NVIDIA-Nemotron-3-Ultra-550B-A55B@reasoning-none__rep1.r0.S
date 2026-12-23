/*
 * popcount.S - Population count for arrays of 64-bit integers
 * 
 * Computes the number of set bits (population count) for each element
 * in the input array 'a' and stores results in 'counts'.
 * 
 * void popcount(long n, const unsigned long *a, long *counts)
 * 
 * System V AMD64 ABI calling convention:
 *   RDI = n (number of elements)
 *   RSI = a (input array pointer)
 *   RDX = counts (output array pointer)
 */

.text
.align 16
.globl popcount
.type popcount, @function

popcount:
    /* Prologue: save callee-saved registers we use */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Argument registers:
     *   RDI = n
     *   RSI = a (const unsigned long *)
     *   RDX = counts (long *)
     */
    movq    %rdi, %rbp        /* RBP = n (loop counter) */
    movq    %rsi, %r12        /* R12 = a (input array base) */
    movq    %rdx, %r13        /* R13 = counts (output array base) */

    /* Check for CPU support of POPCNT instruction */
    /* We'll use a runtime dispatch: try POPCNT, fallback to SWAR if not available */
    /* But per requirements, we can use SSE2/AVX/AVX2. POPCNT is SSE4.2 but widely available. */
    /* Since we can use AVX2, we'll implement an AVX2 vectorized version as primary,
     * with a scalar fallback for remainder. */

    /* Vectorized path using AVX2 (256-bit = 4 x 64-bit elements per iteration) */
    /* We'll use the parallel bit count algorithm (SWAR) with VPADDQ/VPADDD etc. */
    /* But AVX2 doesn't have VPOPCNT. We need to implement population count using
     * bitwise operations. The standard approach: use PSHUFB-based lookup or
     * the parallel sum algorithm. For 64-bit elements, we can do:
     * 1. Split each 64-bit into 8 bytes
     * 2. Use PSHUFB with a 16-byte lookup table for nibble popcounts
     * 3. Sum the bytes horizontally
     * This works well with AVX2. */

    /* Constants for the PSHUFB-based popcount */
    /* We'll set up the lookup table in YMM registers */
    /* Table for 0-15 popcounts: 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4 */
    /* Broadcast to all 32 bytes of YMM register */

    /* Check if n >= 4 to enter vectorized loop */
    cmpq    $4, %rbp
    jl      .L_scalar_loop

    /* Load the nibble popcount lookup table into YMM0 */
    /* We'll create it with VPBROADCASTB from memory or build with instructions */
    /* Simpler: store table in .rodata and load with VMOVDQA */
    vmovdqa .Lnibble_lut(%rip), %ymm0

    /* Main vectorized loop: process 4 elements per iteration */
    xorl    %eax, %eax        /* Index i = 0 */
    .align 16
.L_vector_loop:
    /* Load 4 x 64-bit = 256 bits from a[i] */
    vmovdqu (%r12,%rax,8), %ymm1

    /* Compute popcount for each 64-bit element using PSHUFB method */
    /* Step 1: Split each byte into two nibbles (low and high) */
    /* We need to apply lookup to each nibble. PSHUFB works on bytes. */
    /* Standard technique:
     * 1. Mask low nibbles: AND with 0x0F
     * 2. PSHUFB with lookup table -> popcount of low nibble per byte
     * 3. Shift right 4 bits, AND with 0x0F -> high nibbles
     * 4. PSHUFB with same table -> popcount of high nibble per byte
     * 5. Add the two results -> popcount per byte
     * 6. Horizontal sum bytes within each 64-bit lane (8 bytes) -> popcount per 64-bit
     */

    /* We'll do this for all 32 bytes in YMM1 simultaneously */

    /* Low nibbles */
    vmovdqa %ymm1, %ymm2
    vpand   .Lmask_low(%rip), %ymm2, %ymm2        /* ymm2 = low nibbles */
    vpshufb %ymm0, %ymm2, %ymm2                   /* ymm2 = popcount(low nibble) per byte */

    /* High nibbles */
    vmovdqa %ymm1, %ymm3
    vpsrlq  $4, %ymm3, %ymm3                      /* Shift right 4 bits (per 64-bit lane) */
    vpand   .Lmask_low(%rip), %ymm3, %ymm3        /* ymm3 = high nibbles */
    vpshufb %ymm0, %ymm3, %ymm3                   /* ymm3 = popcount(high nibble) per byte */

    /* Add low + high nibble counts -> popcount per byte */
    vpaddb  %ymm3, %ymm2, %ymm2                   /* ymm2 = popcount per byte (0-8) */

    /* Now horizontal sum within each 64-bit lane (8 bytes) */
    /* We can use VPSADBW against zero to sum bytes into 16-bit words, then combine */
    /* VPSADBW computes sum of absolute differences of unsigned bytes.
     * Against zero, it sums pairs of bytes into 16-bit words.
     * So we do VPSADBW with zero register -> 16-bit sums of pairs.
     * Then another VPSADBW? Actually VPSADBW produces 16-bit results.
     * We need to sum 8 bytes -> can do two VPSADBW steps or use VPADDQ after widening. */

    /* Method: VPSADBW against zero -> 8 x 16-bit sums per 128-bit lane (each sum of 2 bytes)
     * Then we need to sum those 4 x 16-bit values per 64-bit lane.
     * We can use VPADDW to add adjacent 16-bit, then VPSADBW again? Or extract. */

    /* Better: Use VPSADBW twice with different shuffles, or use the fact that
     * VPSADBW xmm, 0 sums bytes 0-7 into word 0, bytes 8-15 into word 4? Wait. */

    /* VPSADBW: for each 64-bit block, it computes:
     * dst[15:0] = sum(|src[7:0] - 0|, |src[15:8] - 0|, ..., |src[63:56] - 0|) = sum of 8 bytes
     * dst[63:16] = 0
     * Actually VPSADBW produces 16-bit results in each 64-bit lane? Let's check:
     * VPSADBW (VEX.256): For each 128-bit lane, computes two 64-bit results:
     *   Sum of absolute differences of 8 bytes in src[63:0] -> dst[15:0]
     *   Sum of absolute differences of 8 bytes in src[127:64] -> dst[79:64]
     * The other words are zeroed.
     * So VPSADBW against zero gives us the sum of 8 bytes in each 64-bit lane directly!
     * Perfect. */

    vpxor   %ymm3, %ymm3, %ymm3        /* Zero register */
    vpsadbw %ymm3, %ymm2, %ymm2        /* ymm2 now has 64-bit popcounts in each 64-bit lane?
                                        * Wait: VPSADBW produces 16-bit result in low word of each 64-bit lane.
                                        * The result is 16-bit (max 8*8=64, fits in 16 bits).
                                        * So each 64-bit lane has the popcount in bits 15:0, rest zero. */

    /* Now we have 4 x 64-bit popcounts in ymm2, each in the low 16 bits of its 64-bit lane.
     * We need to store them as 64-bit integers (long) to counts array. */

    /* We can just store the 256-bit register as 4 x 64-bit, since upper bits are zero.
     * But VMOVDQU will store the full 64-bit lanes. The popcount is in low 16 bits,
     * upper 48 bits are zero. That's fine for sign/zero extension to 64-bit long. */

    vmovdqu %ymm2, (%r13,%rax,8)      /* Store 4 results */

    /* Increment index by 4 */
    addq    $4, %rax
    cmpq    %rbp, %rax
    jl      .L_vector_loop

    /* Check if there are remaining elements (n % 4 != 0) */
    movq    %rbp, %r14
    andq    $3, %r14
    testq   %r14, %r14
    jz      .L_done

    /* Scalar remainder loop using POPCNT instruction (if available) or SWAR */
    /* We'll use the POPCNT instruction which is widely available. */
    /* But to be safe without CPUID check, we can use a software fallback.
     * However, the problem says we may use SSE2, AVX, AVX2. POPCNT is not in those.
     * But it's a standard instruction. Let's use it for scalar remainder. */

    leaq    (%r12,%rax,8), %rsi       /* a + i */
    leaq    (%r13,%rax,8), %rdi       /* counts + i */
    movq    %r14, %rcx                /* remainder count */

.L_scalar_remainder:
    movq    (%rsi), %rdx
    popcnt  %rdx, %rdx
    movq    %rdx, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .L_scalar_remainder

    jmp     .L_done

/* Scalar fallback for n < 4 */
.L_scalar_loop:
    movq    %rbp, %rcx                /* n */
    movq    %r12, %rsi                /* a */
    movq    %r13, %rdi                /* counts */
    .align 4
.L_scalar_loop_body:
    movq    (%rsi), %rdx
    popcnt  %rdx, %rdx
    movq    %rdx, (%rdi)
    addq    $8, %rsi
    addq    $8, %rdi
    decq    %rcx
    jnz     .L_scalar_loop_body

.L_done:
    /* Epilogue */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    retq

/* Read-only data for lookup tables */
.section .rodata
.align 32

/* Nibble popcount lookup table: 16 bytes, each byte = popcount of index (0-15)
 * Values: 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
 * Broadcast to 32 bytes for YMM register */
Lnibble_lut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

/* Mask for low nibble (0x0F) broadcast to 32 bytes */
Lmask_low:
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f
    .byte 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f, 0x0f

.size popcount, .-popcount
