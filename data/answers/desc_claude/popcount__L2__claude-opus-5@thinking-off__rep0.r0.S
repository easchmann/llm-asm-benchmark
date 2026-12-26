/* popcount: counts_i = popcount(a_i)
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * Main loop: AVX2 nibble lookup (vpshufb) processing 4 qwords per iteration.
 * Tail: scalar SWAR popcount (no POPCNT instruction used).
 */

    .text
    .globl  popcount
    .type   popcount, @function
    .align  16
popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Decide whether to use the AVX2 path. */
    cmpq    $4, %rdi
    jl      .Lscalar_head

    /* ---- AVX2 vector path ---- */
    vmovdqa .Lnib_lut(%rip), %ymm5      /* nibble popcount table (x2 lanes) */
    vmovdqa .Llow_mask(%rip), %ymm6     /* 0x0f bytes */
    vpxor   %xmm7, %xmm7, %xmm7         /* zero */

    movq    %rdi, %rcx
    andq    $-4, %rcx                   /* rcx = number of elements in vector part */
    xorq    %rax, %rax                  /* index i */

    .align  16
.Lvec_loop:
    vmovdqu (%rsi,%rax,8), %ymm0        /* 4 x u64 */

    vpand   %ymm0, %ymm6, %ymm1         /* low nibbles */
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm2, %ymm6, %ymm2         /* high nibbles */

    vpshufb %ymm1, %ymm5, %ymm1         /* per-byte popcount of low nibbles */
    vpshufb %ymm2, %ymm5, %ymm2         /* per-byte popcount of high nibbles */
    vpaddb  %ymm2, %ymm1, %ymm1         /* per-byte popcounts, each <= 8 */

    vpsadbw %ymm7, %ymm1, %ymm1         /* sum bytes within each qword -> qword */

    vmovdqu %ymm1, (%rdx,%rax,8)

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lvec_loop

    vzeroupper

    /* remaining elements: rax .. rdi-1 */
    cmpq    %rdi, %rax
    jae     .Ldone
    jmp     .Lscalar_loop

.Lscalar_head:
    xorq    %rax, %rax

    /* ---- scalar SWAR tail ---- */
    .align  16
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

    /* x = (x + (x >> 4)) & 0x0f0f... */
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
    .align  32
.Lnib_lut:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .align  32
.Llow_mask:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

    .section .note.GNU-stack,"",@progbits
