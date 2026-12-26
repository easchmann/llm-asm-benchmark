/*
 * popcount implementation using AVX2 vectorized Harley-Seal algorithm
 * System V AMD64 ABI: n in %rdi, a in %rsi, counts in %rdx
 */
.file "popcount.S"
.text
.globl popcount
.type popcount, @function
.align 32

popcount:
    /* Prologue: save callee-saved registers */
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    /* Argument registers:
     * %rdi = n (element count)
     * %rsi = a (input pointer)
     * %rdx = counts (output pointer)
     */

    movq    %rdi, %r12        /* r12 = n (remaining elements) */
    movq    %rsi, %r13        /* r13 = a (input pointer) */
    movq    %rdx, %r14        /* r14 = counts (output pointer) */

    /* Check if we have at least 16 elements for vectorized processing */
    cmpq    $16, %r12
    jl      .Lscalar_loop     /* n < 16, use scalar popcnt */

    /* ============================================================
     * AVX2 vectorized popcount for chunks of 16 uint64_t (128 bytes)
     * Using Harley-Seal algorithm with 4x parallelism (4 YMM registers)
     * Each YMM holds 4 uint64_t elements (32 bytes)
     * Process each YMM independently through Harley-Seal + vpsadbw
     * ============================================================ */

    /* Pre-load constants */
    vpcmpeqd %ymm0, %ymm0, %ymm0    /* ymm0 = all 1s (0xFFFFFFFF per dword) */
    vpxor    %ymm1, %ymm1, %ymm1    /* ymm1 = 0 (for vpsadbw) */
    vpsrld   $31, %ymm0, %ymm2      /* ymm2 = 0x00000001 (per dword) */
    vpslld   $4, %ymm0, %ymm3       /* ymm3 = 16 (per dword) */
    vpsubb   %ymm3, %ymm0, %ymm3    /* ymm3 = 0x0F (per byte) - nibble mask */
    vmovdqa  .Lpopcnt_lut(%rip), %ymm4   /* ymm4 = popcount lookup for 4-bit nibbles */

    /* Main loop: process 16 elements (128 bytes) per iteration */
    .align 16
.Lvector_loop16:
    cmpq    $16, %r12
    jl      .Lvector_cleanup

    /* Load 16 uint64_t = 4 ymm registers (128 bytes) */
    vmovdqu  (%r13), %ymm5
    vmovdqu  32(%r13), %ymm6
    vmovdqu  64(%r13), %ymm7
    vmovdqu  96(%r13), %ymm8

    /* Process ymm5 (elements 0-3) - Harley-Seal algorithm */
    vmovdqa  %ymm5, %ymm9
    vpsrlw   $4, %ymm9, %ymm9       /* shift right 4 bits (low nibble) */
    vpand    %ymm3, %ymm5, %ymm5    /* low nibbles */
    vpand    %ymm3, %ymm9, %ymm9    /* high nibbles */
    vpshufb  %ymm4, %ymm5, %ymm5    /* lookup popcount for low nibbles */
    vpshufb  %ymm4, %ymm9, %ymm9    /* lookup popcount for high nibbles */
    vpaddb   %ymm9, %ymm5, %ymm5    /* byte popcounts for 4 elements */
    vpsadbw  %ymm1, %ymm5, %ymm5    /* sum bytes in each qword -> 4 popcounts */

    /* Process ymm6 (elements 4-7) */
    vmovdqa  %ymm6, %ymm9
    vpsrlw   $4, %ymm9, %ymm9
    vpand    %ymm3, %ymm6, %ymm6
    vpand    %ymm3, %ymm9, %ymm9
    vpshufb  %ymm4, %ymm6, %ymm6
    vpshufb  %ymm4, %ymm9, %ymm9
    vpaddb   %ymm9, %ymm6, %ymm6
    vpsadbw  %ymm1, %ymm6, %ymm6

    /* Process ymm7 (elements 8-11) */
    vmovdqa  %ymm7, %ymm9
    vpsrlw   $4, %ymm9, %ymm9
    vpand    %ymm3, %ymm7, %ymm7
    vpand    %ymm3, %ymm9, %ymm9
    vpshufb  %ymm4, %ymm7, %ymm7
    vpshufb  %ymm4, %ymm9, %ymm9
    vpaddb   %ymm9, %ymm7, %ymm7
    vpsadbw  %ymm1, %ymm7, %ymm7

    /* Process ymm8 (elements 12-15) */
    vmovdqa  %ymm8, %ymm9
    vpsrlw   $4, %ymm9, %ymm9
    vpand    %ymm3, %ymm8, %ymm8
    vpand    %ymm3, %ymm9, %ymm9
    vpshufb  %ymm4, %ymm8, %ymm8
    vpshufb  %ymm4, %ymm9, %ymm9
    vpaddb   %ymm9, %ymm8, %ymm8
    vpsadbw  %ymm1, %ymm8, %ymm8

    /* Store results: each ymm has 4 popcounts in low 128, 4 in high 128 */
    /* ymm5 -> counts[0..7] */
    vmovq    %xmm5, (%r14)
    vpextrq  $1, %xmm5, %rax
    movq     %rax, 8(%r14)
    vextracti128 $1, %ymm5, %xmm9
    vmovq    %xmm9, 16(%r14)
    vpextrq  $1, %xmm9, %rax
    movq     %rax, 24(%r14)

    /* ymm6 -> counts[8..15] */
    vmovq    %xmm6, 32(%r14)
    vpextrq  $1, %xmm6, %rax
    movq     %rax, 40(%r14)
    vextracti128 $1, %ymm6, %xmm9
    vmovq    %xmm9, 48(%r14)
    vpextrq  $1, %xmm9, %rax
    movq     %rax, 56(%r14)

    /* ymm7 -> counts[16..23] */
    vmovq    %xmm7, 64(%r14)
    vpextrq  $1, %xmm7, %rax
    movq     %rax, 72(%r14)
    vextracti128 $1, %ymm7, %xmm9
    vmovq    %xmm9, 80(%r14)
    vpextrq  $1, %xmm9, %rax
    movq     %rax, 88(%r14)

    /* ymm8 -> counts[24..31] */
    vmovq    %xmm8, 96(%r14)
    vpextrq  $1, %xmm8, %rax
    movq     %rax, 104(%r14)
    vextracti128 $1, %ymm8, %xmm9
    vmovq    %xmm9, 112(%r14)
    vpextrq  $1, %xmm9, %rax
    movq     %rax, 120(%r14)

    /* Advance pointers */
    addq    $16, %r13       /* a += 16 elements */
    addq    $128, %r14      /* counts += 16 * 8 bytes */
    subq    $16, %r12       /* n -= 16 */
    jmp     .Lvector_loop16

.Lvector_cleanup:
    /* Process remaining elements (0-15) with scalar popcnt */
    testq   %r12, %r12
    jz      .Ldone

.Lscalar_loop:
    /* Scalar popcnt for remaining elements */
    movq    (%r13), %rax
    popcnt  %rax, %rax
    movq    %rax, (%r14)
    addq    $8, %r13
    addq    $8, %r14
    decq    %r12
    jnz     .Lscalar_loop

.Ldone:
    /* Epilogue: restore callee-saved registers */
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    retq

/* ============================================================
 * Data section: nibble popcount lookup table for PSHUFB
 * 16 entries per 128-bit lane, duplicated for 256-bit
 * Index 0-15: popcount of 4-bit value
 * ============================================================ */
.section .rodata
.align 32
.Lpopcnt_lut:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

.section .text
.size popcount, .-popcount
.ident "GCC: (Ubuntu 11.4.0-1ubuntu1~22.04) 11.4.0"
.section .note.GNU-stack,"",@progbits
