/* popcount.S
 * void popcount(long n, const unsigned long *a, long *counts);
 *
 * counts[i] = number of set bits in a[i], for 0 <= i < n.
 *
 * Main loop (AVX2, 4 elements per iteration):
 *   - split each byte into low and high nibbles
 *   - look up per-nibble bit counts with VPSHUFB
 *   - add the two lookups to get per-byte bit counts (0..8)
 *   - VPSADBW against zero sums each group of 8 bytes into a 64-bit lane,
 *     which is exactly the popcount of each qword
 *
 * Tail (fewer than 4 elements left): scalar SWAR popcount in GPRs.
 */

    .text
    .globl popcount
    .type popcount, @function

popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    movq    %rdi, %rcx              /* rcx = remaining elements */
    cmpq    $4, %rcx
    jb      .Ltail_setup

    vmovdqa .Llut(%rip), %ymm6      /* nibble popcount table (both 128-bit lanes) */
    vmovdqa .Lnib(%rip), %ymm7      /* 0x0f mask per byte */
    vpxor   %xmm8, %xmm8, %xmm8     /* zero for VPSADBW (zero-extends to ymm8) */

.Lvec:
    vmovdqu (%rsi), %ymm0           /* 4 x 64-bit inputs */
    vpsrlw  $4, %ymm0, %ymm1        /* shift high nibbles down (word shift; masked below) */
    vpand   %ymm7, %ymm0, %ymm0     /* low nibbles */
    vpand   %ymm7, %ymm1, %ymm1     /* high nibbles */
    vpshufb %ymm0, %ymm6, %ymm0     /* popcount of each low nibble */
    vpshufb %ymm1, %ymm6, %ymm1     /* popcount of each high nibble */
    vpaddb  %ymm1, %ymm0, %ymm0     /* popcount of each byte (0..8) */
    vpsadbw %ymm8, %ymm0, %ymm0     /* sum bytes within each qword -> popcount */
    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rcx
    cmpq    $4, %rcx
    jae     .Lvec

    vzeroupper

.Ltail_setup:
    testq   %rcx, %rcx
    jz      .Ldone

    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    movabsq $0x0101010101010101, %r11

.Ltail_loop:
    movq    (%rsi), %rax

    /* x = x - ((x >> 1) & 0x5555...) */
    movq    %rax, %rdi
    shrq    $1, %rdi
    andq    %r8, %rdi
    subq    %rdi, %rax

    /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
    movq    %rax, %rdi
    andq    %r9, %rax
    shrq    $2, %rdi
    andq    %r9, %rdi
    addq    %rdi, %rax

    /* x = (x + (x >> 4)) & 0x0f0f... */
    movq    %rax, %rdi
    shrq    $4, %rdi
    addq    %rdi, %rax
    andq    %r10, %rax

    /* top byte of x * 0x0101... is the total count */
    imulq   %r11, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rcx
    jnz     .Ltail_loop

.Ldone:
    ret

    .size popcount, .-popcount

    .section .rodata
    .p2align 5
.Llut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lnib:
    .fill 32, 1, 0x0f

    .section .note.GNU-stack,"",@progbits
