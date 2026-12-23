/* popcount: counts[i] = popcount(a[i]) for i in [0, n)
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * x86-64 System V, GNU as, AT&T syntax.
 * Uses AVX2 (vpshufb nibble lookup) for the bulk, scalar SWAR for the tail.
 */

    .text
    .globl  popcount
    .type   popcount, @function
    .align  16

popcount:
    testq   %rdi, %rdi
    jle     .Ldone                  /* n <= 0: nothing to do (n >= 1 per spec) */

    xorl    %eax, %eax              /* i = 0 */

    cmpq    $4, %rdi
    jl      .Ltail                  /* fewer than 4 elements -> scalar */

    /* --- constants for the vector path --- */
    vmovdqa .Lnib_mask(%rip), %ymm5     /* 0x0f in every byte            */
    vmovdqa .Lnib_lut(%rip),  %ymm6     /* popcount of each nibble value */
    vpxor   %xmm7, %xmm7, %xmm7         /* zero, for vpsadbw             */

    /* number of full 4-element groups: (n & ~3) */
    movq    %rdi, %r8
    andq    $-4, %r8

    .align  16
.Lvec4:
    vmovdqu (%rsi,%rax,8), %ymm0        /* 4 x u64 */

    /* split into low / high nibbles */
    vpand   %ymm5, %ymm0, %ymm1         /* low nibbles  */
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm5, %ymm2, %ymm2         /* high nibbles */

    /* per-nibble popcount via byte shuffle lookup */
    vpshufb %ymm1, %ymm6, %ymm1
    vpshufb %ymm2, %ymm6, %ymm2
    vpaddb  %ymm2, %ymm1, %ymm0         /* per-byte popcount, 0..8 each  */

    /* horizontal sum of bytes within each 64-bit lane */
    vpsadbw %ymm7, %ymm0, %ymm0         /* -> 4 x u64 counts (0..64)     */

    vmovdqu %ymm0, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %r8, %rax
    jb      .Lvec4

    vzeroupper

    cmpq    %rdi, %rax
    jae     .Ldone

    /* --- scalar tail: SWAR popcount, 0..3 remaining elements --- */
    .align  16
.Ltail:
    movq    (%rsi,%rax,8), %rcx         /* x */

    movq    %rcx, %r8
    shrq    $1, %r8
    movabsq $0x5555555555555555, %r9
    andq    %r9, %r8
    subq    %r8, %rcx                   /* x -= (x >> 1) & 0x5555...     */

    movabsq $0x3333333333333333, %r9
    movq    %rcx, %r8
    shrq    $2, %r8
    andq    %r9, %r8
    andq    %r9, %rcx
    addq    %r8, %rcx                   /* 2-bit fields -> 4-bit fields  */

    movq    %rcx, %r8
    shrq    $4, %r8
    addq    %r8, %rcx
    movabsq $0x0f0f0f0f0f0f0f0f, %r9
    andq    %r9, %rcx                   /* per-byte counts               */

    movabsq $0x0101010101010101, %r9
    imulq   %r9, %rcx                   /* sum bytes into top byte       */
    shrq    $56, %rcx

    movq    %rcx, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Ltail

.Ldone:
    ret

    .size   popcount, .-popcount

    .section .rodata
    .align  32
.Lnib_mask:
    .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte   0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
.Lnib_lut:
    /* popcount(0..15), replicated per 128-bit lane for vpshufb */
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .section .note.GNU-stack,"",@progbits
