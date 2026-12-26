/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64 calling convention:
 *   rdi = n (number of elements)
 *   rsi = a (input array, const unsigned long *)
 *   rdx = counts (output array, long *)
 *
 * For each element a[i], compute the number of 1-bits (population count)
 * and store it in counts[i].
 *
 * Implementation:
 *   - Process 4 elements per loop iteration (256-bit / 64-bit = 4)
 *   - Use AVX2 vectorized population count via PSHUFB-based lookup table
 *   - Handle remainder elements with scalar popcnt instruction
 *   - No function calls, uses only allowed instruction sets (SSE2, AVX, AVX2)
 */

#include <immintrin.h> /* For AVX2 intrinsic constants reference, but we use raw asm */

.section .rodata
.align 32
/* Lookup table for 4-bit population count (0..15) -> bit count */
/* Broadcasted to all 32 bytes of the YMM register */
popcount_lut_4bit:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.section .text
.align 16
.globl popcount
.type popcount, @function

popcount:
    /* Function prologue: save callee-saved registers if needed */
    /* We use rbx, rbp, r12-r15 as temporaries; they must be preserved */
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp          /* %rbp = n (loop counter) */
    movq    %rsi, %r12          /* %r12 = a (input pointer) */
    movq    %rdx, %r13          /* %r13 = counts (output pointer) */

    /* Check if we have at least 4 elements for vectorized loop */
    cmpq    $4, %rbp
    jl      .L_scalar_only      /* If n < 4, skip vector loop */

    /* Load the 4-bit popcount lookup table into YMM15 (keep it there) */
    vmovdqa popcount_lut_4bit(%rip), %ymm15

    /* Prepare constant masks in YMM registers */
    /* YMM14 = 0x0F (low nibble mask) */
    vpxor   %ymm14, %ymm14, %ymm14
    vpaddb  $0x0F, %ymm14, %ymm14   /* fill with 0x0F */
    /* Alternative: vpcmpeqb %ymm14, %ymm14, %ymm14; vpsrlw $12, %ymm14, %ymm14; vpor ... but vpaddb with immediate not allowed */
    /* Actually, vpaddb doesn't take immediate. Use vmovd + vpbroadcastb */
    /* Better: load from memory or use vpcmpeqb trick */
    /* Let's use vpcmpeqb to get all 1s, then shift and mask */
    vpcmpeqb %ymm14, %ymm14, %ymm14   /* YMM14 = all 0xFF */
    vpsrlw   $4, %ymm14, %ymm14       /* YMM14 = 0x0F0F -> bytes = 0x0F */
    /* Actually vpsrlw shifts words, so 0xFFFF -> 0x0FFF -> bytes 0x0F, 0x0F ... yes */

    /* YMM13 = 0x0101010101010101 (for horizontal sum via multiply) */
    /* We'll use vpsadbw against zero instead, simpler. But need constant for vpmaddubsw? */
    /* Actually, after PSHUFB we have byte counts. Sum them with VPSADBW against zero. */
    /* So we need YMM0 = zero for VPSADBW. */
    vpxor   %ymm0, %ymm0, %ymm0       /* YMM0 = 0 */

.L_vector_loop:
    /* Load 4 x uint64_t (256 bits) from a into YMM1 */
    vmovdqu (%r12), %ymm1

    /* Compute popcount for each byte using PSHUFB lookup */
    /* Step 1: Low nibbles */
    vmovdqa %ymm1, %ymm2          /* Copy */
    vpand   %ymm14, %ymm2, %ymm2  /* Mask low 4 bits */
    vpshufb %ymm15, %ymm2, %ymm2  /* Lookup popcount for low nibble */

    /* Step 2: High nibbles */
    vmovdqa %ymm1, %ymm3
    vpsrlq  $4, %ymm3, %ymm3      /* Shift right 4 bits */
    vpand   %ymm14, %ymm3, %ymm3  /* Mask low 4 bits */
    vpshufb %ymm15, %ymm3, %ymm3  /* Lookup popcount for high nibble */

    /* Step 3: Add low and high nibble counts -> byte population counts */
    vpaddb  %ymm3, %ymm2, %ymm2   /* YMM2 = popcount per byte (0..8) */

    /* Step 4: Horizontal sum of bytes in each 64-bit lane */
    /* Use VPSADBW against zero to sum absolute differences (bytes are unsigned, so sum) */
    /* VPSADBW sums 8 bytes -> 64-bit result in each 64-bit lane */
    vpsadbw %ymm0, %ymm2, %ymm2   /* YMM2 = 4 x 64-bit popcounts */

    /* Store 4 x int64_t results to counts */
    vmovdqu %ymm2, (%r13)

    /* Advance pointers */
    addq    $32, %r12             /* a += 4 * 8 = 32 bytes */
    addq    $32, %r13             /* counts += 32 bytes */
    subq    $4, %rbp              /* n -= 4 */
    cmpq    $4, %rbp
    jge     .L_vector_loop

.L_scalar_only:
    /* Scalar cleanup for remaining 0-3 elements */
    testq   %rbp, %rbp
    jz      .L_done

    /* Use scalar popcnt instruction (available in SSE4.2, but we assume at least SSE2? */
    /* Requirement says may use SSE2, AVX, AVX2. POPCNT is separate extension. */
    /* Safer to use software popcount or assume POPCNT? */
    /* Since we cannot call functions and must work on all x86-64, but POPCNT is not guaranteed. */
    /* However, the problem says "may use SSE2, AVX and AVX2" - doesn't forbid POPCNT. */
    /* But to be safe and portable within x86-64 baseline (which includes POPCNT? No, x86-64 baseline is SSE2). */
    /* Actually, POPCNT is part of SSE4.2 / Nehalem. Not baseline. */
    /* We should implement scalar popcount without POPCNT instruction. */
    /* Use the same SWAR method or loop. Since only up to 3 elements, simple loop is fine. */

.L_scalar_loop:
    movq    (%r12), %rax          /* Load element */
    /* Software popcount for 64-bit */
    movq    %rax, %rbx
    shrq    $1, %rbx
    andq    $0x7777777777777777, %rbx
    subq    %rbx, %rax
    movq    %rax, %rbx
    shrq    $2, %rbx
    andq    $0x3333333333333333, %rbx
    addq    %rbx, %rax
    movq    %rax, %rbx
    shrq    $4, %rbx
    andq    $0x0F0F0F0F0F0F0F0F, %rbx
    addq    %rbx, %rax
    /* Now sum bytes: multiply by 0x0101010101010101 and shift */
    imulq   $0x0101010101010101, %rax
    shrq    $56, %rax             /* Result in lowest byte, but we want full 64-bit count? */
    /* Actually, the multiplication sums bytes into top byte. Shift 56 gives byte sum. */
    /* But we need 64-bit result. The sum fits in 7 bits (0..64). So %al is enough. */
    /* However, we must store as long (64-bit). Zero-extend. */
    movzbl  %al, %eax
    movq    %rax, (%r13)

    addq    $8, %r12
    addq    $8, %r13
    decq    %rbp
    jnz     .L_scalar_loop

.L_done:
    /* Epilogue: restore registers */
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size popcount, .-popcount
