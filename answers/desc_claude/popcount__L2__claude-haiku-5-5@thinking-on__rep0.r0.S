/* popcount(long n, const unsigned long *a, long *counts)
 *   counts[i] = number of set bits in a[i], for 0 <= i < n.
 *
 * System V AMD64 ABI:
 *   rdi = n, rsi = a, rdx = counts
 *
 * Main loop: AVX2, 4 elements per iteration. Per-byte popcount via the
 * vpshufb nibble lookup, then vpsadbw against zero sums each group of
 * 8 bytes into a 64-bit lane, which is exactly the element popcount.
 * Tail (n mod 4): scalar SWAR popcount, so no POPCNT instruction is needed.
 * No AVX-512, no calls to other functions.
 */

    .section .rodata
    .p2align 5
.Lnibble_mask:
    .fill 32, 1, 0x0f
.Lpshufb_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .text
    .globl popcount
    .type popcount, @function
popcount:
    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %rcx
    shr     $2, %rcx                 /* rcx = n / 4 (vector blocks) */
    mov     %rdi, %r10
    and     $3, %r10                 /* r10 = n % 4 (tail elements) */

    test    %rcx, %rcx
    jz      .Lvec_done

    vbroadcasti128 .Lpshufb_lut(%rip), %ymm4   /* nibble popcount table */
    vmovdqa .Lnibble_mask(%rip), %ymm3         /* 0x0f in every byte */
    vpxor   %ymm6, %ymm6, %ymm6                /* zero for vpsadbw */

.Lvec_loop:
    vmovdqu (%rsi), %ymm0                      /* 4 input qwords */
    vpsrlw  $4, %ymm0, %ymm2                   /* shift high nibbles down */
    vpand   %ymm3, %ymm0, %ymm1                /* low nibbles */
    vpand   %ymm3, %ymm2, %ymm2                /* high nibbles */
    vpshufb %ymm1, %ymm4, %ymm1                /* popcount of low nibbles */
    vpshufb %ymm2, %ymm4, %ymm2                /* popcount of high nibbles */
    vpaddb  %ymm2, %ymm1, %ymm1                /* per-byte popcount (0..8) */
    vpsadbw %ymm6, %ymm1, %ymm1                /* sum bytes into each qword */
    vmovdqu %ymm1, (%rdx)

    add     $32, %rsi
    add     $32, %rdx
    dec     %rcx
    jnz     .Lvec_loop

.Lvec_done:
    vzeroupper

    test    %r10, %r10
    jz      .Ldone

.Ltail_loop:
    mov     (%rsi), %rax

    /* x = x - ((x >> 1) & 0x5555...) */
    mov     %rax, %r8
    shr     $1, %r8
    movabs  $0x5555555555555555, %r9
    and     %r9, %r8
    sub     %r8, %rax

    /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
    movabs  $0x3333333333333333, %r9
    mov     %rax, %r8
    and     %r9, %rax
    shr     $2, %r8
    and     %r9, %r8
    add     %r8, %rax

    /* x = (x + (x >> 4)) & 0x0f0f... */
    mov     %rax, %r8
    shr     $4, %r8
    add     %r8, %rax
    movabs  $0x0f0f0f0f0f0f0f0f, %r9
    and     %r9, %rax

    /* horizontal byte sum via multiply */
    movabs  $0x0101010101010101, %r9
    imul    %r9, %rax
    shr     $56, %rax

    mov     %rax, (%rdx)
    add     $8, %rsi
    add     $8, %rdx
    dec     %r10
    jnz     .Ltail_loop

.Ldone:
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
