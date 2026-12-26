/* popcount(long n, const unsigned long *a, long *counts) */
/* rdi = n, rsi = a, rdx = counts                          */

    .text
    .globl  popcount
    .type   popcount, @function
    .align  16
popcount:
    /* zero vector */
    vpxor   %ymm6, %ymm6, %ymm6

    /* load nibble popcount lookup table (replicated in both lanes) */
    lea     .Lpctab(%rip), %rax
    vmovdqa (%rax), %ymm7

    /* load mask 0x0f..0f */
    lea     .Lmask0f(%rip), %rax
    vmovdqa (%rax), %ymm5

.Lvec_loop:
    cmpq    $4, %rdi
    jl      .Ltail

    /* ymm0 = a[i..i+3] (32 bytes) */
    vmovdqu (%rsi), %ymm0

    /* extract high nibble of every byte:
       there is no vpsrlb, so shift by words and mask.
       (v >> 4) & 0x0f per byte yields the high nibble of that
       byte, since bits 0..3 of each shifted byte come from bits
       4..7 of the same byte. */
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm5, %ymm2, %ymm2

    /* extract low nibble of every byte */
    vpand   %ymm5, %ymm0, %ymm1

    /* lookup popcount of each nibble (per 128-bit lane) */
    vpshufb %ymm1, %ymm7, %ymm1
    vpshufb %ymm2, %ymm7, %ymm2

    /* sum lo + hi nibble popcounts per byte */
    vpaddb  %ymm2, %ymm1, %ymm0

    /* sum bytes within each 64-bit lane == bit count per 64-bit word */
    vpsadbw %ymm6, %ymm0, %ymm0

    /* store results for counts[i..i+3] */
    vmovdqu %ymm0, (%rdx)

    addq    $32, %rsi
    addq    $32, %rdx
    subq    $4, %rdi
    jmp     .Lvec_loop

.Ltail:
    /* scalar bit-trick loop for remaining 0..3 elements */
    testq   %rdi, %rdi
    jle     .Ldone

    movq    (%rsi), %r8
    xorl    %ecx, %ecx
.Lcount_bits:
    testq   %r8, %r8
    je      .Lstore
    leaq    -1(%r8), %r9
    andq    %r9, %r8
    incq    %rcx
    jmp     .Lcount_bits
.Lstore:
    movq    %rcx, (%rdx)

    addq    $8, %rsi
    addq    $8, %rdx
    decq    %rdi
    jmp     .Ltail

.Ldone:
    vzeroupper
    ret
    .size   popcount, . - popcount

    .section .rodata
    .align 32
/* popcount of nibble 0..15, replicated for both 128-bit lanes */
.Lpctab:
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4
    .byte 0, 1, 1, 2, 1, 2, 2, 3, 1, 2, 2, 3, 2, 3, 3, 4

    .align 32
.Lmask0f:
    .rept 32
    .byte 0x0f
    .endr
