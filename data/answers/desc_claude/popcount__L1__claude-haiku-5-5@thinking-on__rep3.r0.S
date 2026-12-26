/* popcount.S
 * void popcount(long n, const unsigned long *a, long *counts)
 * counts[i] = number of set bits in a[i]
 *
 * System V AMD64 ABI: rdi = n, rsi = a, rdx = counts.
 * Main loop: AVX2, 4 elements per iteration. Per-byte popcount uses a
 * nibble lookup table (vpshufb), then vpsadbw sums the bytes of each
 * 64-bit lane into that lane's count.
 * Tail: scalar SWAR popcount, so no extra ISA extensions are required.
 * Uses no calls and no AVX-512.
 */

    .section .rodata
    .p2align 5
.Llut:                              /* nibble popcount table, duplicated per 128-bit lane */
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Llowmask:
    .rept 32
    .byte 0x0f
    .endr

    .text
    .globl popcount
    .type popcount, @function
popcount:
    /* rdi = n, rsi = a, rdx = counts */
    vmovdqa .Llut(%rip), %ymm4          /* nibble LUT */
    vmovdqa .Llowmask(%rip), %ymm5      /* 0x0f per byte */
    vpxor   %ymm6, %ymm6, %ymm6         /* zero for vpsadbw */

    xor     %ecx, %ecx                  /* i = 0 */
    lea     -4(%rdi), %r9               /* last start index for a 4-wide block is n-4 */
    cmp     %r9, %rcx
    jg      .Ltail

.Lvloop:
    vmovdqu (%rsi,%rcx,8), %ymm0        /* load a[i..i+3] */
    vpand   %ymm5, %ymm0, %ymm1         /* low nibbles */
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm5, %ymm2, %ymm2         /* high nibbles */
    vpshufb %ymm1, %ymm4, %ymm1         /* popcount(low nibble) per byte */
    vpshufb %ymm2, %ymm4, %ymm2         /* popcount(high nibble) per byte */
    vpaddb  %ymm2, %ymm1, %ymm1         /* popcount per byte (0..8) */
    vpsadbw %ymm6, %ymm1, %ymm1         /* sum of 8 bytes into each qword */
    vmovdqu %ymm1, (%rdx,%rcx,8)        /* store counts[i..i+3] */
    add     $4, %rcx
    cmp     %r9, %rcx
    jle     .Lvloop

.Ltail:
    cmp     %rdi, %rcx
    jge     .Ldone

.Lsloop:
    mov     (%rsi,%rcx,8), %rax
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
    mov     %rax, (%rdx,%rcx,8)
    inc     %rcx
    cmp     %rdi, %rcx
    jl      .Lsloop

.Ldone:
    vzeroupper
    ret
    .size popcount, .-popcount

    .section .note.GNU-stack,"",@progbits
