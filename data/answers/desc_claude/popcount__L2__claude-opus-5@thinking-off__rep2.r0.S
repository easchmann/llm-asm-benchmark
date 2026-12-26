    .text
    .globl popcount
    .type   popcount, @function

/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *
 *   rdi = n  (long, >= 1)
 *   rsi = a       (const unsigned long *)
 *   rdx = counts  (long *)
 *
 *   counts[i] = popcount(a[i])  for 0 <= i < n
 *
 * Vector path : AVX2 PSHUFB nibble lookup + PSADBW, 4 qwords/iteration.
 * Scalar tail : SWAR popcount (no POPCNT instruction required).
 * No AVX-512. No calls.
 */

popcount:
    testq   %rdi, %rdi
    jle     .Ldone                      /* defensive: nothing to do */

    movq    %rdi, %r11                  /* r11 = n  (keep for both loops) */
    xorl    %eax, %eax                  /* rax = i = 0 */

    cmpq    $4, %r11
    jb      .Lscalar_setup              /* < 4 elements -> scalar only */

    /* ---------------- AVX2 main loop ---------------- */
    vmovdqa .Lnibble_lut(%rip), %ymm5   /* popcnt(0..15) in each 128-bit lane */
    vmovdqa .Llow_mask(%rip), %ymm6     /* 0x0F repeated in every byte */
    vpxor   %xmm7, %xmm7, %xmm7         /* all zeros */

    movq    %r11, %rcx
    andq    $-4, %rcx                   /* rcx = n & ~3 = vector element count */

    .p2align 4
.Lvec_loop:
    vmovdqu (%rsi,%rax,8), %ymm0        /* load 4 x unsigned long */

    vpand   %ymm0, %ymm6, %ymm1         /* low nibbles  */
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm2, %ymm6, %ymm2         /* high nibbles */

    vpshufb %ymm1, %ymm5, %ymm1         /* popcount of each low nibble  */
    vpshufb %ymm2, %ymm5, %ymm2         /* popcount of each high nibble */

    vpaddb  %ymm2, %ymm1, %ymm1         /* per-byte popcount (<= 8 each) */
    vpsadbw %ymm7, %ymm1, %ymm1         /* sum the 8 bytes of each qword */

    vmovdqu %ymm1, (%rdx,%rax,8)        /* store 4 x long */

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec_loop

    vzeroupper

    cmpq    %r11, %rax
    jae     .Ldone

    /* ---------------- scalar tail (0..3 elements) ---------------- */
.Lscalar_setup:
    movabsq $0x5555555555555555, %r8
    movabsq $0x3333333333333333, %r9
    movabsq $0x0f0f0f0f0f0f0f0f, %r10

    .p2align 4
.Lscalar_loop:
    movq    (%rsi,%rax,8), %rcx         /* x */

    /* x = x - ((x >> 1) & 0x5555...) */
    movq    %rcx, %rdi
    shrq    $1, %rdi
    andq    %r8, %rdi
    subq    %rdi, %rcx

    /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
    movq    %rcx, %rdi
    shrq    $2, %rdi
    andq    %r9, %rcx
    andq    %r9, %rdi
    addq    %rdi, %rcx

    /* x = (x + (x >> 4)) & 0x0f0f... */
    movq    %rcx, %rdi
    shrq    $4, %rdi
    addq    %rdi, %rcx
    andq    %r10, %rcx

    /* x = (x * 0x0101010101010101) >> 56 */
    movabsq $0x0101010101010101, %rdi
    imulq   %rdi, %rcx
    shrq    $56, %rcx

    movq    %rcx, (%rdx,%rax,8)

    incq    %rax
    cmpq    %r11, %rax
    jb      .Lscalar_loop

.Ldone:
    ret

    .size   popcount, .-popcount

    .section .rodata
    .p2align 5
.Lnibble_lut:
    /* popcount of nibble values 0..15, replicated for both 128-bit lanes */
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Llow_mask:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

    .section .note.GNU-stack,"",@progbits
