/*
 * prefix_sum - Inclusive prefix sum (scan) of 64-bit integers.
 *              AVX2 implementation processing 4 elements per iteration.
 *
 * Calling convention (System V AMD64 ABI):
 *   RDI = n (number of elements, >= 1)
 *   RSI = a (const long *input)
 *   RDX = out (long *output)
 */
#include <linux/unistd.h>  /* Not strictly needed, but good practice for .S files */

.section .text
.balign 16
.globl prefix_sum
.type prefix_sum, @function

prefix_sum:
    /* ------------------------------------------------------------
     * Setup: compute vector iteration count (n_full = n / 4)
     *        and scalar remainder (rem = n % 4).
     * ------------------------------------------------------------ */
    mov     %rdi, %rax            # RAX = n
    shr     $2, %rax              # RAX = n / 4  (n_full)
    mov     %rax, %rcx            # RCX = vector loop counter
    and     $3, %rdi              # RDI = n % 4  (remainder)
    mov     %rdi, %r11            # R11 = remainder counter

    /* Running total (scalar) starts at 0 */
    xor     %r10, %r10            # R10 = 0

    /* Zero vector for vpalignr shifts */
    vxorps  %ymm0, %ymm0, %ymm0   # YMM0 = 0

    /* If no full vectors, jump straight to scalar tail */
    test    %rcx, %rcx
    jz      .Lscalar_loop

    /* ------------------------------------------------------------
     * Vector loop: process 4 elements (32 bytes) per iteration.
     * ------------------------------------------------------------ */
.Lvector_loop:
    /* Load 4 elements (unaligned) */
    vmovdqu (%rsi), %ymm1         # YMM1 = a[i..i+3]

    /* Broadcast running total to all 4 lanes */
    vpbroadcastq %r10, %ymm2      # YMM2 = [R10, R10, R10, R10]

    /* Add running total to the loaded vector */
    vpaddq  %ymm2, %ymm1, %ymm1   # YMM1 += YMM2

    /* Inclusive scan inside the vector (Blelloch-style, two steps) */
    /* Step 1: shift right by 8 bytes (one element) */
    vpalignr $8, %ymm0, %ymm1, %ymm3   # YMM3 = [0, a0, a1, a2]
    vpaddq  %ymm3, %ymm1, %ymm1        # YMM1 = [a0, a0+a1, a1+a2, a2+a3]

    /* Step 2: shift right by 16 bytes (two elements) */
    vpalignr $16, %ymm0, %ymm1, %ymm3  # YMM3 = [0, 0, a0, a0+a1]
    vpaddq  %ymm3, %ymm1, %ymm1        # YMM1 = [a0, a0+a1, a0+a1+a2, a0+a1+a2+a3]

    /* Store the 4 results */
    vmovdqu %ymm1, (%rdx)

    /* Extract highest lane (index 3) as new running total */
    vextracti128 $1, %ymm1, %xmm3      # XMM3 = high 128 bits (lanes 2,3)
    vpextrq $1, %xmm3, %r10            # R10 = lane 3 (overall index 3)

    /* Advance pointers by 32 bytes (4 * 8) */
    add     $32, %rsi
    add     $32, %rdx

    /* Loop */
    dec     %rcx
    jnz     .Lvector_loop

    /* ------------------------------------------------------------
     * Scalar tail: handle remaining 0..3 elements.
     * ------------------------------------------------------------ */
.Lscalar_loop:
    test    %r11, %r11
    jz      .Ldone

.Lscalar_iter:
    mov     (%rsi), %rax          # Load next element
    add     %r10, %rax            # Add running total
    mov     %rax, (%rdx)          # Store result
    mov     %rax, %r10            # Update running total

    add     $8, %rsi              # Advance input pointer
    add     $8, %rdx              # Advance output pointer
    dec     %r11
    jnz     .Lscalar_iter

.Ldone:
    ret

.size prefix_sum, .-prefix_sum
