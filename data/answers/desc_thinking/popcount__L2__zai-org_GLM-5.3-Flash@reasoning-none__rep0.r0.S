/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * counts[i] = number of set bits in a[i], for 0 <= i < n.
 * Computes 4 elements per iteration with AVX2; handles the
 * remainder (n % 4) one element per iteration (no overread/overwrite).
 *
 * System V AMD64: %rdi = n, %rsi = a, %rdx = counts.
 */

    .text
    .globl  popcount
    .type   popcount, @function
    .align  16
popcount:
    /* %rdi = n (>= 1), %rsi = a, %rdx = counts */

    vpxor   %xmm6, %xmm6, %xmm6         /* ymm6 = 0 (VEX zeroes upper half too) */
    vmovdqa .Lmask0f(%rip), %ymm4       /* 0x0f in every byte */
    vmovdqa .Lnibcnt(%rip), %ymm5       /* nibble bit-count table (duplicated in both 128-bit lanes) */

    mov     %rdi, %rax
    and     $3, %rax                    /* tail element count: n % 4 */
    mov     %rdi, %rcx
    shr     $2, %rcx                    /* number of 4-element groups */
    test    %rcx, %rcx
    je      .Ltail

    /* ---- main loop: 4 elements (32 bytes) per iteration ---- */
.Lgroup:
    vmovdqu (%rsi), %ymm0               /* load 4 uint64 */
    vpsrlw  $4, %ymm0, %ymm1            /* words >> 4 (contamination masked off next) */
    vpand   %ymm4, %ymm1, %ymm1         /* high nibble of every byte */
    vpand   %ymm4, %ymm0, %ymm2         /* low  nibble of every byte */
    vpshufb %ymm2, %ymm5, %ymm2         /* bits in low nibbles  */
    vpshufb %ymm1, %ymm5, %ymm1         /* bits in high nibbles */
    vpaddb  %ymm1, %ymm2, %ymm2         /* bits in each byte (<= 8, no overflow) */
    vpsadbw %ymm6, %ymm2, %ymm2         /* sum 8 bytes -> low 16 bits of each qword lane = popcount(a) */
    vmovdqu %ymm2, (%rdx)
    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jne     .Lgroup

.Ltail:
    test    %rax, %rax
    je      .Ldone

    /* ---- tail loop: one element per iteration ---- */
.Lone:
    vpbroadcastq (%rsi), %ymm0          /* element replicated into all 4 lanes */
    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm4, %ymm1, %ymm1
    vpand   %ymm4, %ymm0, %ymm2
    vpshufb %ymm2, %ymm5, %ymm2
    vpshufb %ymm1, %ymm5, %ymm1
    vpaddb  %ymm1, %ymm2, %ymm2
    vpsadbw %ymm6, %ymm2, %ymm2         /* all lanes hold same popcount */
    vextracti128 $0, %ymm2, %xmm0
    vmovq   %xmm0, (%rdx)               /* store one 64-bit count */
    add     $8, %rsi
    add     $8, %rdx
    dec     %rax
    jne     .Lone

.Ldone:
    vzeroupper
    ret

    .size popcount, . - popcount

    .section .rodata
    .align 32
.Lmask0f:
    .rept 32
    .byte 0x0f
    .endr
    .align 32
.Lnibcnt:
    /* bit counts of nibbles 0..15, duplicated for the two 128-bit lanes of vpshufb */
    .rept 2
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .endr
