/*
 * AXPY implementation: y = a*x + y
 * x86-64, GNU Assembler (GAS), AT&T syntax
 * System V AMD64 ABI
 * Uses AVX2 + FMA (vfmadd231pd)
 */

#include <linux/unistd.h>

.text
.balign 32
.globl axpy
.type axpy, @function

axpy:
    /* 
     * Arguments (System V AMD64 ABI):
     *   RDI = n (long)
     *   XMM0 = a (double)
     *   RSI = x (const double*)
     *   RDX = y (double*)
     */
    
    testq   %rdi, %rdi          # n <= 0 check
    jle     .Lreturn

    /* Broadcast scalar 'a' to all 4 lanes of YMM0 */
    vbroadcastsd %xmm0, %ymm0

    /* Main loop: process 16 doubles (4 YMM registers) per iteration */
    movq    %rdi, %rcx
    shrq    $4, %rcx            # rcx = n / 16
    je      .Lremainder_4       # Less than 16 elements

    .p2align 4
.Lloop16:
    /* Load 4 vectors from x (unaligned) */
    vmovupd (%rsi), %ymm1
    vmovupd 32(%rsi), %ymm2
    vmovupd 64(%rsi), %ymm3
    vmovupd 96(%rsi), %ymm4

    /* Load 4 vectors from y (unaligned) */
    vmovupd (%rdx), %ymm5
    vmovupd 32(%rdx), %ymm6
    vmovupd 64(%rdx), %ymm7
    vmovupd 96(%rdx), %ymm8

    /* FMA: y = a * x + y  (ymm5-8 = ymm1-4 * ymm0 + ymm5-8) */
    vfmadd231pd %ymm1, %ymm0, %ymm5
    vfmadd231pd %ymm2, %ymm0, %ymm6
    vfmadd231pd %ymm3, %ymm0, %ymm7
    vfmadd231pd %ymm4, %ymm0, %ymm8

    /* Store results to y */
    vmovupd %ymm5, (%rdx)
    vmovupd %ymm6, 32(%rdx)
    vmovupd %ymm7, 64(%rdx)
    vmovupd %ymm8, 96(%rdx)

    /* Advance pointers by 16 doubles = 128 bytes */
    addq    $128, %rsi
    addq    $128, %rdx

    decq    %rcx
    jne     .Lloop16

.Lremainder_4:
    /* Handle remaining elements (n % 16) */
    andq    $15, %rdi           # rdi = n % 16
    je      .Lreturn

    /* Process 4-element chunks (1 YMM) */
    cmpq    $4, %rdi
    jl      .Lscalar_loop

    .p2align 4
.Lloop4:
    vmovupd (%rsi), %ymm1
    vmovupd (%rdx), %ymm2
    vfmadd231pd %ymm1, %ymm0, %ymm2
    vmovupd %ymm2, (%rdx)

    addq    $32, %rsi           # 4 * 8 = 32 bytes
    addq    $32, %rdx
    subq    $4, %rdi
    cmpq    $4, %rdi
    jge     .Lloop4

.Lscalar_loop:
    /* Process remaining 1-3 elements with scalar SSE2 */
    testq   %rdi, %rdi
    je      .Lreturn

    .p2align 4
.Lscalar:
    vmovsd  (%rsi), %xmm1       # Load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1 # xmm1 = a * x[i]
    vaddsd  (%rdx), %xmm1, %xmm1# xmm1 += y[i]
    vmovsd  %xmm1, (%rdx)       # Store y[i]

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jne     .Lscalar

.Lreturn:
    vzeroupper                  # Clean upper YMM state for ABI compatibility
    ret

.size axpy, .-axpy
