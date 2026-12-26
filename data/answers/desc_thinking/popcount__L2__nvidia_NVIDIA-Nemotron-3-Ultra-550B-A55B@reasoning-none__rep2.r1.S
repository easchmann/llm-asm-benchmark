/*
 * x86-64 assembly implementation of popcount
 * Computes population count (number of set bits) for each 64-bit element
 * 
 * void popcount(long n, const unsigned long *a, long *counts)
 * 
 * System V AMD64 calling convention:
 *   rdi = n (count)
 *   rsi = a (input array)
 *   rdx = counts (output array)
 */

.section .text
.globl popcount
.type popcount, @function
popcount:
    /* Check if we have at least 4 elements for AVX2 path */
    cmpq $4, %rdi
    jl .L_scalar_loop

    /* Vectorized loop: process 4 elements per iteration using PSHUFB-based popcount */
    /* This works on all AVX2-capable CPUs without requiring VPOPCNTDQ */
.L_vector_main:
    cmpq $4, %rdi
    jl .L_vector_tail

    /* Load 4x64-bit elements (256 bits) */
    vmovdqu (%rsi), %ymm0
    addq $32, %rsi

    /* AVX2 popcount using PSHUFB lookup table method */
    /* Split each byte into low/high nibbles and use lookup table */

    /* Extract low nibbles: ymm1 = ymm0 & 0x0F */
    vmovdqa .L_nibble_mask(%rip), %ymm1
    vpand %ymm0, %ymm1, %ymm1

    /* Extract high nibbles: ymm2 = (ymm0 >> 4) & 0x0F */
    vpsrlq $4, %ymm0, %ymm2
    vpand %ymm1, %ymm2, %ymm2

    /* Lookup popcount for low nibbles */
    vmovdqa .L_popcnt_table(%rip), %ymm3
    vpshufb %ymm1, %ymm3, %ymm1

    /* Lookup popcount for high nibbles */
    vpshufb %ymm2, %ymm3, %ymm2

    /* Sum low + high nibble counts = popcount per byte */
    vpaddb %ymm2, %ymm1, %ymm1

    /* Horizontal sum within each 64-bit lane */
    /* Sum pairs of bytes -> 16-bit counts */
    vpsadbw %ymm1, %ymm1, %ymm1

    /* vpsadbw produces 64-bit sums in each 64-bit lane (sum of 8 bytes) */
    /* Result is already the popcount for each 64-bit element */

    /* Store 4x64-bit results */
    vmovdqu %ymm1, (%rdx)
    addq $32, %rdx

    subq $4, %rdi
    jmp .L_vector_main

.L_vector_tail:
    /* Handle remaining 1-3 elements with scalar popcnt */
    testq %rdi, %rdi
    jz .L_done

.L_scalar_tail:
    popcnt (%rsi), %rax
    movq %rax, (%rdx)
    addq $8, %rsi
    addq $8, %rdx
    decq %rdi
    jnz .L_scalar_tail

.L_done:
    ret

.L_scalar_loop:
    /* Scalar fallback for small n (< 4) */
    testq %rdi, %rdi
    jz .L_done
    jmp .L_scalar_tail

/* Constants for vectorized popcount */
.section .rodata
.align 32
.L_nibble_mask:
    .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F
    .quad 0x0F0F0F0F0F0F0F0F, 0x0F0F0F0F0F0F0F0F

.L_popcnt_table:
    /* Popcount for values 0-15 */
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.section .text
.size popcount, .-popcount
