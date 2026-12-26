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
 *   - Handle remainder elements with scalar SWAR popcount
 *   - No function calls, uses only allowed instruction sets (SSE2, AVX, AVX2)
 */

.section .rodata
.align 32
/* Lookup table for 4-bit population count (0..15) -> bit count */
/* Each 16-byte lane contains the same lookup table for independent lane operation */
popcount_lut_4bit:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

/* Constant masks for scalar SWAR popcount */
.align 16
swar_mask1:  .quad 0x7777777777777777
swar_mask2:  .quad 0x3333333333333333
swar_mask4:  .quad 0x0F0F0F0F0F0F0F0F
swar_mul:    .quad 0x0101010101010101

.section .text
.align 16
.globl popcount
.type popcount, @function

popcount:
    /* Save callee-saved registers */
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
    vpcmpeqb %ymm14, %ymm14, %ymm14   /* YMM14 = all 0xFF */
    vpsrlw   $4, %ymm14, %ymm14       /* YMM14 = 0x0F0F -> bytes = 0x0F */

    /* YMM0 = zero for VPSADBW */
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

    /* Preload SWAR constants into registers */
    movq    swar_mask1(%rip), %r14
    movq    swar_mask2(%rip), %r15
    movq    swar_mask4(%rip), %rbx
    movq    swar_mul(%rip), %r10

.L_scalar_loop:
    movq    (%r12), %rax          /* Load element */

    /* Software popcount for 64-bit (SWAR algorithm) */
    movq    %rax, %rcx
    shrq    $1, %rcx
    andq    %r14, %rcx            /* mask1 = 0x7777777777777777 */
    subq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $2, %rcx
    andq    %r15, %rcx            /* mask2 = 0x3333333333333333 */
    addq    %rcx, %rax

    movq    %rax, %rcx
    shrq    $4, %rcx
    andq    %rbx, %rcx            /* mask4 = 0x0F0F0F0F0F0F0F0F */
    addq    %rcx, %rax

    /* Now sum bytes: multiply by 0x0101010101010101 and shift */
    imulq   %r10, %rax            /* mul = 0x0101010101010101 */
    shrq    $56, %rax             /* Result in lowest byte (0..64) */

    movq    %rax, (%r13)          /* Store 64-bit count */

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
