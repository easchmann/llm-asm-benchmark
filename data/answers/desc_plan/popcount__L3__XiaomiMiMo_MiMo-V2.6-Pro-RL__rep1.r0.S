/*
 * popcount(long n, const unsigned long *a, long *counts)
 *
 * SysV AMD64 ABI:  n = %rdi, a = %rsi, counts = %rdx
 *
 * Strategy:
 *   - vector phase (AVX2, 256-bit): 4 elements (32 bytes) per iteration,
 *     parallel SWAR popcount, finished with VPSADBW against zero so that
 *     each 64-bit lane receives the sum of its eight byte-counts.
 *   - scalar tail (baseline x86-64): the n & 3 leftover elements, same SWAR
 *     algorithm in 64-bit GPR form, finished with the 0x01..01 multiply
 *     and a shift by 56.
 *
 * No calls, no memory tables, no stack usage, no callee-saved registers.
 * All vector memory accesses are unaligned forms (no alignment assumed).
 */

        .text
        .globl  popcount
        .type   popcount, @function
        .p2align 4
popcount:
        /* nr = n & 3  -> %r8 ; nv = n >> 2 -> %rdi (then used as counter) */
        movq    %rdi, %r8
        andq    $3, %r8
        shrq    $2, %rdi

        /* ---- vector constants (all lanes identical 64-bit patterns) ---- */
        /* AVX2 has no immediate broadcast form: movabs -> vmovq -> vpbroadcastq */
        movabs  $0x5555555555555555, %r11
        vmovq   %r11, %xmm2
        vpbroadcastq %xmm2, %ymm2
        movabs  $0x3333333333333333, %r11
        vmovq   %r11, %xmm3
        vpbroadcastq %xmm3, %ymm3
        movabs  $0x0F0F0F0F0F0F0F0F, %r11
        vmovq   %r11, %xmm4
        vpbroadcastq %xmm4, %ymm4
        vpxor   %ymm5, %ymm5, %ymm5              /* zero register */

        test    %rdi, %rdi
        jz      .Ltail

        /* ---- vector loop: floor(n/4) iterations, 32 bytes in / out ---- */
        .p2align 4
.Lvloop:
        vmovdqu (%rsi), %ymm0                     /* 4 elements            */
        vpsrlq  $1, %ymm0, %ymm1                  /* (x >> 1)              */
        vpand   %ymm2, %ymm1, %ymm1               /* & 0x55..              */
        vpsubq  %ymm1, %ymm0, %ymm0               /* x - t  (2-bit fields) */
        vpsrlq  $2, %ymm0, %ymm1
        vpand   %ymm3, %ymm1, %ymm1               /* (x >> 2) & 0x33..     */
        vpand   %ymm3, %ymm0, %ymm0               /* x & 0x33..            */
        vpaddq  %ymm1, %ymm0, %ymm0               /* 4-bit fields          */
        vpsrlq  $4, %ymm0, %ymm1
        vpaddq  %ymm1, %ymm0, %ymm0               /* x + (x >> 4)          */
        vpand   %ymm4, %ymm0, %ymm0               /* & 0x0F..: byte counts */
        vpsadbw %ymm5, %ymm0, %ymm0               /* sum bytes per lane     */
        vmovdqu %ymm0, (%rdx)                     /* 4 counts = 4 longs    */
        addq    $32, %rsi
        addq    $32, %rdx
        decq    %rdi
        jnz     .Lvloop

        /* ---- scalar tail: n & 3 elements ---- */
.Ltail:
        test    %r8, %r8
        jz      .Ldone

        movabs  $0x5555555555555555, %rcx
        movabs  $0x3333333333333333, %r9
        movabs  $0x0F0F0F0F0F0F0F0F, %r10
        movabs  $0x0101010101010101, %r11

        .p2align 4
.Lsloop:
        movq    (%rsi), %rax
        movq    %rax, %rdi
        shrq    $1, %rdi
        andq    %rcx, %rdi
        subq    %rdi, %rax                        /* 2-bit fields          */
        movq    %rax, %rdi
        shrq    $2, %rdi
        andq    %r9, %rdi
        andq    %r9, %rax
        addq    %rdi, %rax                        /* 4-bit fields          */
        movq    %rax, %rdi
        shrq    $4, %rdi
        addq    %rdi, %rax
        andq    %r10, %rax                        /* byte counts           */
        imulq   %r11, %rax
        shrq    $56, %rax                         /* total count (0..64)   */
        movq    %rax, (%rdx)
        addq    $8, %rsi
        addq    $8, %rdx
        decq    %r8
        jnz     .Lsloop

.Ldone:
        vzeroupper
        ret

        .size   popcount, .-popcount

        .section .note.GNU-stack,"",@progbits
