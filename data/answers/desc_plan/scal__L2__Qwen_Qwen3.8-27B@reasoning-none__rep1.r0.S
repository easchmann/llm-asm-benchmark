/*
 * void scal(long n, double a, double *x)
 *
 * System V AMD64 ABI:
 *   %rdi  : n
 *   %xmm0 : a
 *   %rsi  : x
 */

    .globl scal
    .text
    .p2align 4
scal:
    /* Copy n to %rax for use as loop counter */
    movq    %rdi, %rax

    /* Broadcast scalar 'a' from %xmm0 to %ymm0 */
    vbroadcastsd %xmm0, %ymm0

    /* Main AVX loop: process 4 doubles at a time */
    /* Check if we have at least 4 elements remaining */
    cmpq    $4, %rax
    jl      L_scalar_start

.L_avx_loop:
    /* Load 4 doubles from x */
    vmovupd (%rsi), %ymm1
    /* Multiply element-wise by broadcasted scalar */
    vmulpd  %ymm0, %ymm1, %ymm1
    /* Store result back to x */
    vmovupd %ymm1, (%rsi)
    /* Advance pointer by 32 bytes (4 doubles) */
    addq    $32, %rsi
    /* Decrement count by 4 */
    subq    $4, %rax
    /* Check if we can continue with AVX */
    cmpq    $4, %rax
    jge     .L_avx_loop

    /* Tail handling: 0 to 3 elements remaining */
L_scalar_start:
    /* If no elements remain, we're done */
    cmpq    $0, %rax
    je      .L_end

.L_scalar_loop:
    /* Load 1 double */
    movsd   (%rsi), %xmm1
    /* Multiply by scalar */
    mulsd   %xmm0, %xmm1
    /* Store result back */
    movsd   %xmm1, (%rsi)
    /* Advance pointer by 8 bytes */
    addq    $8, %rsi
    /* Decrement count */
    subq    $1, %rax
    /* Loop if more elements remain */
    jnz     .L_scalar_loop

.L_end:
    ret
