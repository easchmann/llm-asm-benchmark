    .text
    .globl  popcount
    .type   popcount, @function

/* void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n
 *   rsi = a
 *   rdx = counts
 *
 * Uses the AVX2 PSHUFB nibble-lookup popcount for 4 qwords at a time,
 * with a scalar SWAR popcount for the remainder.
 */
popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx              /* i = 0 */

    /* Need at least 4 elements to use the vector loop. */
    movq    %rdi, %r8
    andq    $-4, %r8                /* r8 = n & ~3 : vector trip count */
    testq   %r8, %r8
    jz      .Ltail

    vmovdqa .Lnib_lut(%rip), %ymm3  /* nibble -> popcount table (x2 lanes) */
    vmovdqa .Llow_mask(%rip), %ymm4 /* 0x0f broadcast */
    vpxor   %xmm5, %xmm5, %xmm5     /* zero */

    .p2align 4
.Lvec_loop:
    vmovdqu (%rsi,%rcx,8), %ymm0    /* 4 x u64 */

    vpand   %ymm0, %ymm4, %ymm1     /* low nibbles */
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm2, %ymm4, %ymm2     /* high nibbles */

    vpshufb %ymm1, %ymm3, %ymm1     /* popcnt of low nibbles */
    vpshufb %ymm2, %ymm3, %ymm2     /* popcnt of high nibbles */

    vpaddb  %ymm2, %ymm1, %ymm1     /* per-byte popcounts (0..8) */

    /* Horizontally sum the 8 bytes within each qword -> qword counts. */
    vpsadbw %ymm5, %ymm1, %ymm1

    vmovdqu %ymm1, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jb      .Lvec_loop

    vzeroupper

.Ltail:
    cmpq    %rdi, %rcx
    jae     .Ldone

    .p2align 4
.Ltail_loop:
    movq    (%rsi,%rcx,8), %rax

    /* SWAR popcount:
     *   v -= (v >> 1) & 0x5555...
     *   v  = (v & 0x3333...) + ((v >> 2) & 0x3333...)
     *   v  = (v + (v >> 4)) & 0x0f0f...
     *   v *= 0x0101010101010101; v >>= 56
     */
    movq    %rax, %r9
    shrq    $1, %r9
    movabsq $0x5555555555555555, %r10
    andq    %r10, %r9
    subq    %r9, %rax

    movabsq $0x3333333333333333, %r10
    movq    %rax, %r9
    andq    %r10, %r9
    shrq    $2, %rax
    andq    %r10, %rax
    addq    %r9, %rax

    movq    %rax, %r9
    shrq    $4, %r9
    addq    %r9, %rax
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    andq    %r10, %rax

    movabsq $0x0101010101010101, %r10
    imulq   %r10, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Ltail_loop

.Ldone:
    ret

    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.Lnib_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .p2align 5
.Llow_mask:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

    .section .note.GNU-stack,"",@progbits
