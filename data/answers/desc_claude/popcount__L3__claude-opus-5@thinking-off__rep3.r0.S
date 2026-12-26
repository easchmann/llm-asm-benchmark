    .text
    .globl popcount
    .type   popcount, @function

/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 * rdi = n
 * rsi = a
 * rdx = counts
 *
 * Counts set bits of each 64-bit element of a[] into counts[].
 *
 * Vector path (AVX2): Mula's nibble-lookup popcount.
 *   For each byte: lo = b & 0x0f, hi = (b >> 4) & 0x0f
 *   bytepop = LUT[lo] + LUT[hi]   (via vpshufb)
 *   then vpsadbw against zero sums the 8 bytes of each qword.
 *
 * Scalar path: SWAR popcount (no popcnt instruction used).
 */
popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    cmpq    $4, %rdi
    jb      .Lscalar_head          /* fewer than 4 elements: scalar only */

    /* ---- set up AVX2 constants ---- */
    vmovdqa .Lnib_lut(%rip), %ymm3     /* nibble popcount table, x2 lanes */
    vmovdqa .Lmask0f(%rip), %ymm4      /* 0x0f broadcast */
    vpxor   %xmm5, %xmm5, %xmm5        /* ymm5 = 0 */

    movq    %rdi, %rcx
    andq    $-4, %rcx                  /* rcx = n rounded down to mult of 4 */
    xorq    %rax, %rax                 /* index */

    .p2align 4
.Lvec4:
    vmovdqu (%rsi,%rax,8), %ymm0       /* 4 x u64 */

    vpsrlw  $4, %ymm0, %ymm1
    vpand   %ymm4, %ymm0, %ymm0        /* low nibbles  */
    vpand   %ymm4, %ymm1, %ymm1        /* high nibbles */
    vpshufb %ymm0, %ymm3, %ymm0        /* popcnt of low nibbles  */
    vpshufb %ymm1, %ymm3, %ymm1        /* popcnt of high nibbles */
    vpaddb  %ymm1, %ymm0, %ymm0        /* per-byte popcounts (<= 8) */
    vpsadbw %ymm5, %ymm0, %ymm0        /* horizontal sum within each qword */

    vmovdqu %ymm0, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec4

    vzeroupper

    cmpq    %rdi, %rax
    jae     .Ldone
    jmp     .Lscalar_loop

.Lscalar_head:
    xorq    %rax, %rax

    /* ---- scalar SWAR tail: handles remaining (n & 3) elements ---- */
    .p2align 4
.Lscalar_loop:
    movq    (%rsi,%rax,8), %r8

    /* x -= (x >> 1) & 0x5555555555555555 */
    movq    %r8, %r9
    shrq    $1, %r9
    movabsq $0x5555555555555555, %r10
    andq    %r10, %r9
    subq    %r9, %r8

    /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
    movabsq $0x3333333333333333, %r10
    movq    %r8, %r9
    andq    %r10, %r9
    shrq    $2, %r8
    andq    %r10, %r8
    addq    %r9, %r8

    /* x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f */
    movq    %r8, %r9
    shrq    $4, %r9
    addq    %r9, %r8
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    andq    %r10, %r8

    /* x = (x * 0x0101010101010101) >> 56 */
    movabsq $0x0101010101010101, %r10
    imulq   %r10, %r8
    shrq    $56, %r8

    movq    %r8, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar_loop

.Ldone:
    ret

    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.Lnib_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .p2align 5
.Lmask0f:
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f
    .quad 0x0f0f0f0f0f0f0f0f

    .section .note.GNU-stack,"",@progbits
