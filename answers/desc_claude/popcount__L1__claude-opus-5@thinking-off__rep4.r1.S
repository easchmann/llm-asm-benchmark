/* call-id: 054890 */
/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *   counts[i] = popcount(a[i])
 *
 * rdi = n, rsi = a, rdx = counts
 *
 * AVX2 main loop: nibble-table popcount via vpshufb, then vpsadbw
 * against zero to sum the 8 byte-counts within each qword.
 * Scalar tail uses the classic SWAR sideways add.
 *
 * NOTE: no CPUID probing here -- AVX2 is permitted by the spec, and
 * cpuid clobbers rdx/rcx (which hold live arguments), which is exactly
 * what broke the previous version.
 */

    .text
    .globl  popcount
    .type   popcount, @function
    .p2align 4
popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    xorq    %rcx, %rcx                  /* i = 0 */

    cmpq    $4, %rdi
    jl      .Lscalar_loop

    /* ---- AVX2 setup ---- */
    vmovdqa .LC_nibble(%rip), %xmm3
    vinserti128 $1, %xmm3, %ymm3, %ymm3     /* nibble popcount table x2 */
    vpbroadcastb .LC_0f(%rip), %ymm4        /* 0x0f in every byte */
    vpxor   %xmm5, %xmm5, %xmm5             /* zero */

    movq    %rdi, %r9
    andq    $-4, %r9                        /* n & ~3 */

    .p2align 4
.Lloop4:
    vmovdqu (%rsi,%rcx,8), %ymm0

    vpand   %ymm4, %ymm0, %ymm1            /* low nibbles  */
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm4, %ymm2, %ymm2            /* high nibbles */

    vpshufb %ymm1, %ymm3, %ymm1            /* popcount of low nibbles  */
    vpshufb %ymm2, %ymm3, %ymm2            /* popcount of high nibbles */
    vpaddb  %ymm2, %ymm1, %ymm1            /* per-byte popcount (0..8)  */

    vpsadbw %ymm5, %ymm1, %ymm1            /* sum 8 bytes per qword     */

    vmovdqu %ymm1, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %r9, %rcx
    jb      .Lloop4

    vzeroupper

    cmpq    %rdi, %rcx
    jae     .Ldone

/* ---- scalar tail / small-n path ---- */
    .p2align 4
.Lscalar_loop:
    movq    (%rsi,%rcx,8), %rax

    /* x -= (x >> 1) & 0x5555555555555555 */
    movq    %rax, %r8
    shrq    $1, %r8
    movabsq $0x5555555555555555, %r10
    andq    %r10, %r8
    subq    %r8, %rax

    /* x = (x & 0x3333...) + ((x >> 2) & 0x3333...) */
    movabsq $0x3333333333333333, %r10
    movq    %rax, %r8
    shrq    $2, %r8
    andq    %r10, %rax
    andq    %r10, %r8
    addq    %r8, %rax

    /* x = (x + (x >> 4)) & 0x0f0f0f0f0f0f0f0f */
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    andq    %r10, %rax

    /* x = (x * 0x0101010101010101) >> 56 */
    movabsq $0x0101010101010101, %r10
    imulq   %r10, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jb      .Lscalar_loop

.Ldone:
    ret

    .size   popcount, .-popcount

    .section .rodata
    .p2align 4
.LC_nibble:
    .byte   0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
.LC_0f:
    .byte   0x0f

    .section .note.GNU-stack,"",@progbits
