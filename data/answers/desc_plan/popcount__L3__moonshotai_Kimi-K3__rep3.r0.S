/*
 * popcount.S -- x86-64 (System V AMD64), GNU as, AT&T syntax
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 *   rdi = n        (number of elements, n >= 1)
 *   rsi = a        (input array of n unsigned longs)
 *   rdx = counts   (output array of n longs)
 *
 * Main loop: AVX2 nibble-lookup popcount, 4 elements (32 bytes) per
 * iteration.  VPSADBW against zero sums the 8 byte-counts of each
 * 64-bit group independently, yielding four ready 64-bit counts in
 * memory order, stored with a single VMOVDQU.
 *
 * Tail (n mod 4 elements): scalar 64-bit SWAR popcount.
 *
 * No callee-saved registers are used; no stack frame; leaf function.
 */

    .text
    .globl  popcount
    .type   popcount, @function
popcount:
    /* r8 = n rounded down to a multiple of 4 (in elements); rax = index */
    mov     %rdi, %r8
    and     $-4, %r8
    xor     %eax, %eax

    /* tiny n: skip vector constant setup entirely */
    cmp     $4, %rdi
    jl      .Ltail_test

    /* ymm4 = 0x0F in every byte; ymm5 = per-lane nibble popcount LUT;
       ymm6 = zero (SAD reference) */
    vmovdqa .Lmask0f(%rip), %ymm4
    vmovdqa .Llut(%rip), %ymm5
    vpxor   %ymm6, %ymm6, %ymm6

    /* n >= 4 here, so r8 >= 4 > rax: first iteration always executes */
.Lvec:
    vmovdqu (%rsi,%rax,8), %ymm0      /* 4 input elements            */
    vpand   %ymm4, %ymm0, %ymm1       /* low nibbles                 */
    vpsrlw  $4, %ymm0, %ymm2          /* high nibbles shifted down   */
    vpand   %ymm4, %ymm2, %ymm2       /*   (mask shift bleed)        */
    vpshufb %ymm1, %ymm5, %ymm1       /* popcount(low nibble)        */
    vpshufb %ymm2, %ymm5, %ymm2       /* popcount(high nibble)       */
    vpaddb  %ymm2, %ymm1, %ymm0       /* per-byte popcounts 0..8     */
    vpsadbw %ymm6, %ymm0, %ymm0       /* sum 8 bytes per qword       */
    vmovdqu %ymm0, (%rdx,%rax,8)      /* 4 counts, already 64-bit    */
    add     $4, %rax
    cmp     %r8, %rax
    jb      .Lvec

.Ltail_test:
    cmp     %rdi, %rax
    jae     .Ldone

    /* scalar SWAR popcount for the remaining 0..3 elements */
.Ltail:
    mov     (%rsi,%rax,8), %r9        /* x = a[i]                    */
    movabs  $0x5555555555555555, %r11
    mov     %r9, %r10
    shr     $1, %r10
    and     %r11, %r10
    sub     %r10, %r9                 /* x -= (x>>1) & 0x5555...     */
    movabs  $0x3333333333333333, %r11
    mov     %r9, %r10
    shr     $2, %r10
    and     %r11, %r9
    and     %r11, %r10
    add     %r10, %r9                 /* x = (x&m) + ((x>>2)&m)      */
    mov     %r9, %r10
    shr     $4, %r10
    add     %r10, %r9
    movabs  $0x0f0f0f0f0f0f0f0f, %r11
    and     %r11, %r9                 /* x = (x + (x>>4)) & 0x0f0f.. */
    movabs  $0x0101010101010101, %r11
    imul    %r11, %r9                 /* horizontal byte sum in high */
    shr     $56, %r9
    mov     %r9, (%rdx,%rax,8)        /* counts[i] = popcount(a[i])  */
    inc     %rax
    cmp     %rdi, %rax
    jb      .Ltail

.Ldone:
    vzeroupper
    ret
    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.Lmask0f:                             /* 0x0F in every byte */
    .fill   32, 1, 0x0f
    .p2align 5
.Llut:                                /* popcounts of 0..15, one copy
                                         per 128-bit lane (VPSHUFB is
                                         lane-local) */
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .section .note.GNU-stack,"",@progbits
