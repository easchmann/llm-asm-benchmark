/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * System V AMD64 ABI, GNU as, AT&T syntax.
 * Count set bits of every 64-bit element of a[] into counts[].
 *
 * Strategy:
 *   - Main loop processes 8 elements per iteration using AVX2:
 *     the classic SSSE3 nibble-table trick with vpshufb, followed
 *     by vpsadbw to sum the per-byte counts per 64-bit lane.
 *     The vpsadbw result (count in low 16 bits of each qword lane,
 *     upper bits zero) is exactly the count as a 64-bit integer,
 *     so it is stored directly.
 *   - Then a 4-element chunk handled with SSE/AVX 128-bit ops.
 *   - Remaining 0-3 elements handled one at a time with popcnt.
 *
 * Registers used (all caller-saved): rax, rcx, r10, r11, ymm0-ymm7.
 */

    .text
    .globl popcount
    .type popcount, @function
    .p2align 4
popcount:
    /* ymm0 = nibble popcount lookup table (32 bytes = two xmm lanes) */
    leaq    .Ltab(%rip), %rax
    vmovdqu (%rax), %ymm0

    /* ymm1 = 0x0f in every byte (low nibble mask)
       (also serves as the xmm mask via its low 128 bits) */
    vpcmpeqd %ymm1, %ymm1, %ymm1
    vpsrlw   $4, %ymm1, %ymm1

    xorl    %ecx, %ecx          /* i = 0 */
    leaq    -7(%rdi), %r10      /* while (i + 8 <= n) */

.Lloop8:
    cmpq    %r10, %rcx
    jae     .Ltail4

    /* ---- first 4 elements ---- */
    vmovdqu (%rsi,%rcx,8), %ymm2
    vmovdqa %ymm2, %ymm4
    vpsrlw  $4, %ymm2, %ymm5      /* high nibbles per byte (after mask) */
    vpand   %ymm1, %ymm4, %ymm4   /* low nibbles */
    vpand   %ymm1, %ymm5, %ymm5   /* high nibbles */
    vpshufb %ymm4, %ymm0, %ymm4   /* table[low nibble]  */
    vpshufb %ymm5, %ymm0, %ymm5   /* table[high nibble] */
    vpaddb  %ymm5, %ymm4, %ymm4   /* per-byte bit counts */
    vpxor   %ymm5, %ymm5, %ymm5
    vpsadbw %ymm5, %ymm4, %ymm4   /* per-64-bit-lane sum = element popcount */
    vmovdqu %ymm4, (%rdx,%rcx,8)

    /* ---- second 4 elements ---- */
    vmovdqu 32(%rsi,%rcx,8), %ymm3
    vmovdqa %ymm3, %ymm2
    vpsrlw  $4, %ymm2, %ymm4
    vpand   %ymm1, %ymm2, %ymm2
    vpand   %ymm1, %ymm4, %ymm4
    vpshufb %ymm2, %ymm0, %ymm2
    vpshufb %ymm4, %ymm0, %ymm4
    vpaddb  %ymm4, %ymm2, %ymm2
    vpxor   %ymm4, %ymm4, %ymm4
    vpsadbw %ymm4, %ymm2, %ymm2
    vmovdqu %ymm2, 32(%rdx,%rcx,8)

    addq    $8, %rcx
    jmp     .Lloop8

.Ltail4:
    /* remaining = n - i; handle a 4-element chunk with xmm ops */
    movq    %rdi, %r11
    subq    %rcx, %r11
    cmpq    $4, %r11
    jb      .Ltail1

    vmovdqu (%rsi,%rcx,8), %xmm2
    vmovdqa %xmm2, %xmm4
    vpsrlw  $4, %xmm2, %xmm5
    vpand   %xmm1, %xmm4, %xmm4
    vpand   %xmm1, %xmm5, %xmm5
    vpshufb %xmm4, %xmm0, %xmm4
    vpshufb %xmm5, %xmm0, %xmm5
    vpaddb  %xmm5, %xmm4, %xmm4
    vpxor   %xmm5, %xmm5, %xmm5
    vpsadbw %xmm5, %xmm4, %xmm4
    vmovdqu %xmm4, (%rdx,%rcx,8)
    addq    $4, %rcx

.Ltail1:
    /* remaining 0-3 elements, one at a time */
    subq    %rcx, %rdi            /* remaining */
.Lloop1:
    testq   %rdi, %rdi
    je      .Ldone
    popcntq (%rsi,%rcx,8), %rax
    movq    %rax, (%rdx,%rcx,8)
    addq    $1, %rcx
    subq    $1, %rdi
    jmp     .Lloop1

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .rodata
    .p2align 5
.Ltab:
    /* popcount of each nibble, 0..15, repeated for each 128-bit lane */
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
