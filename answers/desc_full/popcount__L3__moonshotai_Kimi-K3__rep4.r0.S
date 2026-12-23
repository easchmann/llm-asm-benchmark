/* popcount.S
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts  (System V AMD64 ABI)
 *
 * For each i in [0, n): counts[i] = number of set bits in a[i].
 *
 * Main loop: AVX2, 4 elements per iteration.
 *   - split each byte into low/high nibbles
 *   - per-nibble popcount via VPSHUFB lookup
 *   - per-qword byte sums via VPSADBW against zero
 * Tail (0..3 elements): scalar SWAR popcount.
 */

    .text
    .globl  popcount
    .type   popcount, @function
    .p2align 4
popcount:
    movq    %rdi, %rcx
    shrq    $2, %rcx                /* number of full 4-element groups */
    jz      .Ltail

    vmovdqa .Lmask0f(%rip), %ymm4   /* 0x0f in every byte */
    vmovdqa .Llut(%rip), %ymm5      /* popcount of each nibble value */
    vpxor   %ymm6, %ymm6, %ymm6     /* zero for VPSADBW */

    .p2align 4
.Lloop4:
    vmovdqu (%rsi), %ymm0           /* 4 x 64-bit inputs */
    vpsrlw  $4, %ymm0, %ymm1        /* high nibbles (with cross-byte junk) */
    vpand   %ymm4, %ymm0, %ymm0     /* low nibbles, isolated */
    vpand   %ymm4, %ymm1, %ymm1     /* high nibbles, isolated */
    vpshufb %ymm0, %ymm5, %ymm0     /* popcount of low nibbles */
    vpshufb %ymm1, %ymm5, %ymm1     /* popcount of high nibbles */
    vpaddb  %ymm1, %ymm0, %ymm0     /* popcount of each byte (0..8) */
    vpsadbw %ymm6, %ymm0, %ymm0     /* sum bytes of each qword -> count */
    vmovdqu %ymm0, (%rdx)
    addq    $32, %rsi
    addq    $32, %rdx
    decq    %rcx
    jnz     .Lloop4

    vzeroupper

.Ltail:
    andl    $3, %edi                /* remaining elements: n & 3 */
    jz      .Ldone
    movl    %edi, %ecx
    .p2align 4
.Lloop1:
    movq    (%rsi), %r8             /* x = a[i] */
    movabsq $0x5555555555555555, %r9
    movq    %r8, %rax
    shrq    $1, %rax
    andq    %r9, %rax
    subq    %rax, %r8               /* x -= (x >> 1) & 0x55.. */
    movabsq $0x3333333333333333, %r9
    movq    %r8, %rax
    shrq    $2, %rax
    andq    %r9, %r8
    andq    %r9, %rax
    addq    %rax, %r8               /* x = (x & 0x33..) + ((x>>2) & 0x33..) */
    movq    %r8, %rax
    shrq    $4, %rax
    addq    %rax, %r8
    movabsq $0x0f0f0f0f0f0f0f0f, %r9
    andq    %r9, %r8                /* x = (x + (x>>4)) & 0x0f.. */
    movabsq $0x0101010101010101, %r9
    imulq   %r9, %r8                /* sum all bytes into top byte */
    shrq    $56, %r8
    movq    %r8, (%rdx)             /* counts[i] = popcount (0..64) */
    addq    $8, %rsi
    addq    $8, %rdx
    decl    %ecx
    jnz     .Lloop1

.Ldone:
    ret
    .size popcount, .-popcount

    .section .rodata
    .p2align 5
.Lmask0f:
    .fill 32, 1, 0x0f
.Llut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .section .note.GNU-stack,"",@progbits
