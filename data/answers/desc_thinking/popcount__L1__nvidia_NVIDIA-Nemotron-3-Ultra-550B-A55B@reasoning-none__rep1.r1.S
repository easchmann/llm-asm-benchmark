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

    /* Check if n >= 4 to enter vectorized loop */
    cmpq    $4, %rbp
    jl      .L_scalar_loop

    /* Load the nibble popcount lookup table into YMM0 */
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
    /* VPSADBW against zero sums 8 bytes in each 64-bit lane into the low 16 bits */
    vpxor   %ymm3, %ymm3, %ymm3        /* Zero register */
    vpsadbw %ymm3, %ymm2, %ymm2        /* ymm2 now has 64-bit popcounts in low 16 bits of each 64-bit lane */

    /* Store 4 results (each 64-bit lane has popcount in low 16 bits, upper bits zero) */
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

    /* Scalar remainder loop using POPCNT instruction */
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

/* .size directive using a label for the end of the function */
.secton .text
.Lpopcount_end:
.previous
.size popcount, .Lpopcount_end - popcount

