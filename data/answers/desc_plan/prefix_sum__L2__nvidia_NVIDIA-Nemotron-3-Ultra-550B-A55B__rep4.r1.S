/*
 * prefix_sum - Inclusive prefix sum (scan) of 64-bit integers.
 *              AVX2 implementation processing 4 elements per iteration,
 *              using XMM registers for intra-lane scans to avoid
 *              potential VPALIGNR YMM encoding issues.
 *
 * Calling convention (System V AMD64 ABI):
 *   RDI = n (number of elements, >= 1)
 *   RSI = a (const long *input)
 *   RDX = out (long *output)
 */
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

    /* Zero vector for vpalignr shifts (XMM) */
    vxorps  %xmm0, %xmm0, %xmm0   # XMM0 = 0

    /* If no full vectors, jump straight to scalar tail */
    test    %rcx, %rcx
    jz      .Lscalar_loop

    /* ------------------------------------------------------------
     * Vector loop: process 4 elements (32 bytes) per iteration.
     * ------------------------------------------------------------ */
.Lvector_loop:
    /* Load 4 elements (unaligned) into YMM1 */
    vmovdqu (%rsi), %ymm1         # YMM1 = a[i..i+3]

    /* Broadcast running total to all 4 lanes (YMM2) */
    vpbroadcastq %r10, %ymm2      # YMM2 = [R10, R10, R10, R10]

    /* Add running total to the loaded vector */
    vpaddq  %ymm2, %ymm1, %ymm1   # YMM1 += YMM2

    /* Split into low and high 128-bit lanes */
    vextracti128 $1, %ymm1, %xmm2     # XMM2 = high lane (elements 2,3)
    /* XMM1 already holds low lane (elements 0,1) */

    /* Inclusive scan within low lane (XMM1) */
    vpalignr $8, %xmm1, %xmm0, %xmm3  # XMM3 = [elem0, 0]
    vpaddq  %xmm3, %xmm1, %xmm1       # XMM1 = [elem0, elem0+elem1]

    /* Inclusive scan within high lane (XMM2) */
    vpalignr $8, %xmm2, %xmm0, %xmm3  # XMM3 = [elem2, 0]
    vpaddq  %xmm3, %xmm2, %xmm2       # XMM2 = [elem2, elem2+elem3]

    /* Propagate sum of first two elements (lane1 of XMM1) to high lane */
    vpextrq $1, %xmm1, %r10           # R10 = XMM1[1] = elem0+elem1
    vpbroadcastq %r10, %xmm3          # XMM3 = [elem0+elem1, elem0+elem1]
    vpaddq  %xmm3, %xmm2, %xmm2       # XMM2 += XMM3

    /* Merge low and high lanes back into YMM1 */
    vinserti128 $1, %xmm2, %ymm1, %ymm1   # YMM1 = [XMM1, XMM2]

    /* Store the 4 results */
    vmovdqu %ymm1, (%rdx)

    /* Extract highest lane (index 3) as new running total */
    vpextrq $1, %xmm2, %r10           # R10 = XMM2[1] = overall index 3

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
