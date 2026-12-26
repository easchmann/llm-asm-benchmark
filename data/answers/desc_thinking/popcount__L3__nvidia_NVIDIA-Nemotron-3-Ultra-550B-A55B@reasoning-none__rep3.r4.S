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

    /* Check if we have at least 4 elements for vectorized processing */
    cmpq    $4, %r12
    jl      .Lscalar_loop     /* n < 4, use scalar popcnt */

    /* ============================================================
     * AVX2 vectorized popcount for chunks of 4 uint64_t (32 bytes)
     * Using Harley-Seal algorithm (PSHUFB-based)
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

    /* Main loop: process 4 elements (32 bytes) per iteration */
    .align 16
.Lvector_loop4:
    cmpq    $4, %r12
    jl      .Lvector_cleanup

    /* Load 4 uint64_t = 1 ymm register (32 bytes) */
    vmovdqu  (%r13), %ymm5

    /* Harley-Seal algorithm on ymm5 */
    vmovdqa  %ymm5, %ymm9
    vpsrlw   $4, %ymm9, %ymm9       /* shift right 4 bits (high nibble -> low) */
    vpand    %ymm3, %ymm5, %ymm5    /* low nibbles (bits 0-3) */
    vpand    %ymm3, %ymm9, %ymm9    /* high nibbles (bits 4-7) */
    vpshufb  %ymm4, %ymm5, %ymm5    /* lookup popcount for low nibbles */
    vpshufb  %ymm4, %ymm9, %ymm9    /* lookup popcount for high nibbles */
    vpaddb   %ymm9, %ymm5, %ymm5    /* byte popcounts for 4 elements */
    vpsadbw  %ymm1, %ymm5, %ymm5    /* sum bytes in each qword -> 4 popcounts */

    /* Store results: ymm5 has 4 popcounts in low 128, 4 in high 128 */
    vmovdqu  %xmm5, (%r14)
    vextracti128 $1, %ymm5, %xmm9
    vmovdqu  %xmm9, 32(%r14)

    /* Advance pointers */
    addq    $4, %r13        /* a += 4 elements */
    addq    $32, %r14       /* counts += 4 * 8 bytes */
    subq    $4, %r12        /* n -= 4 */
    jmp     .Lvector_loop4

.Lvector_cleanup:
    /* Process remaining elements (0-3) with scalar popcnt */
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
