/* popcount: counts_i = popcount(a_i)  for i in [0, n)
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * AVX2 nibble-LUT (vpshufb) + vpsadbw horizontal byte sums.
 * No AVX-512, no POPCNT instruction used (scalar tail uses SWAR).
 */

    .section .rodata
    .align 16
.Llut:                      /* popcount of each 4-bit nibble */
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.Lmask:                     /* low-nibble mask */
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

    .text
    .globl popcount
    .type  popcount, @function

/* ymm5 = nibble LUT, ymm6 = 0x0f mask, ymm7 = zero
 * clobbers ymm8, ymm9 ; \dst may alias \src */
.macro PCNT src, dst
    vpsrlw   $4, \src, %ymm8
    vpand    %ymm6, \src, %ymm9
    vpand    %ymm6, %ymm8, %ymm8
    vpshufb  %ymm9, %ymm5, %ymm9
    vpshufb  %ymm8, %ymm5, %ymm8
    vpaddb   %ymm8, %ymm9, %ymm9
    vpsadbw  %ymm7, %ymm9, \dst
.endm

popcount:
    testq   %rdi, %rdi
    jle     .Lret                    /* n >= 1 guaranteed, but be safe */

    vbroadcasti128 .Llut(%rip), %ymm5
    vbroadcasti128 .Lmask(%rip), %ymm6
    vpxor   %xmm7, %xmm7, %xmm7

    xorq    %rax, %rax               /* element index */

    /* ---- main loop: 16 elements (4 vectors) per iteration ---- */
    movq    %rdi, %r8
    andq    $-16, %r8
    jz      .Lsmall
.Lloop16:
    vmovdqu   (%rsi,%rax,8), %ymm0
    vmovdqu 32(%rsi,%rax,8), %ymm1
    vmovdqu 64(%rsi,%rax,8), %ymm2
    vmovdqu 96(%rsi,%rax,8), %ymm3

    PCNT    %ymm0, %ymm0
    PCNT    %ymm1, %ymm1
    PCNT    %ymm2, %ymm2
    PCNT    %ymm3, %ymm3

    vmovdqu %ymm0,   (%rdx,%rax,8)
    vmovdqu %ymm1, 32(%rdx,%rax,8)
    vmovdqu %ymm2, 64(%rdx,%rax,8)
    vmovdqu %ymm3, 96(%rdx,%rax,8)

    addq    $16, %rax
    cmpq    %r8, %rax
    jb      .Lloop16

.Lsmall:
    /* ---- 4 elements (1 vector) per iteration ---- */
    movq    %rdi, %r8
    andq    $-4, %r8
    cmpq    %r8, %rax
    jae     .Ltail
.Lloop4:
    vmovdqu (%rsi,%rax,8), %ymm0
    PCNT    %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%rax,8)
    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lloop4

.Ltail:
    cmpq    %rdi, %rax
    jae     .Lfini

    movabsq $0x5555555555555555, %r9
    movabsq $0x3333333333333333, %r10
    movabsq $0x0f0f0f0f0f0f0f0f, %r11

.Lloop1:
    movq    (%rsi,%rax,8), %rcx
    /* SWAR popcount */
    movq    %rcx, %r8
    shrq    $1, %r8
    andq    %r9, %r8
    subq    %r8, %rcx                /* pairs */
    movq    %rcx, %r8
    shrq    $2, %r8
    andq    %r10, %r8
    andq    %r10, %rcx
    addq    %r8, %rcx                /* nibbles */
    movq    %rcx, %r8
    shrq    $4, %r8
    addq    %r8, %rcx
    andq    %r11, %rcx               /* bytes, each <= 8 */
    movq    %rcx, %r8
    shrq    $8, %r8
    addq    %r8, %rcx
    movq    %rcx, %r8
    shrq    $16, %r8
    addq    %r8, %rcx
    movq    %rcx, %r8
    shrq    $32, %r8
    addq    %r8, %rcx
    movzbl  %cl, %ecx                /* total <= 64 */
    movq    %rcx, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lloop1

.Lfini:
    vzeroupper
.Lret:
    ret

    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
