/* popcount.S — per-element 64-bit population count
 *
 * void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n, rsi = a, rdx = counts
 *
 * Strategy: AVX2 nibble-table popcount via vpshufb, 4 qwords at a time,
 * then an SSE2 SWAR tail for 2 qwords, then a scalar SWAR tail.
 * No AVX-512, no external calls.
 */

    .section .rodata
    .align 32
/* nibble popcount table, duplicated into both 128-bit lanes */
LC_nib:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .align 32
LC_lowmask:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

/* SWAR constants for the SSE2 path */
    .align 16
LC_m55:
    .quad 0x5555555555555555, 0x5555555555555555
LC_m33:
    .quad 0x3333333333333333, 0x3333333333333333
LC_m0f:
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

    .text
    .globl popcount
    .type  popcount, @function
popcount:
    .cfi_startproc
    testq   %rdi, %rdi
    jle     .Ldone                  /* defensive: n >= 1 per contract */

    xorq    %rax, %rax              /* i = 0 */

    /* ---- AVX2 main loop: 4 elements per iteration ---- */
    movq    %rdi, %rcx
    andq    $-4, %rcx               /* rcx = n & ~3 = vector trip count */
    jz      .Lsse_entry

    vmovdqa LC_nib(%rip),     %ymm5     /* nibble LUT        */
    vmovdqa LC_lowmask(%rip), %ymm6     /* 0x0f broadcast    */
    vpxor   %xmm7, %xmm7, %xmm7         /* zero for vpsadbw  */

.Lavx_loop:
    vmovdqu (%rsi,%rax,8), %ymm0        /* 4 x u64 */

    vpsrlw  $4, %ymm0, %ymm1            /* high nibbles into low positions */
    vpand   %ymm6, %ymm0, %ymm2         /* low nibbles  */
    vpand   %ymm6, %ymm1, %ymm3         /* high nibbles */

    vpshufb %ymm2, %ymm5, %ymm2         /* popcnt(low nibble)  per byte */
    vpshufb %ymm3, %ymm5, %ymm3         /* popcnt(high nibble) per byte */
    vpaddb  %ymm3, %ymm2, %ymm2         /* per-byte popcount, max 8 */

    vpsadbw %ymm7, %ymm2, %ymm2         /* horizontal sum of each 8 bytes
                                           -> per-qword count in low word */

    vmovdqu %ymm2, (%rdx,%rax,8)        /* counts are 0..64, high bits zero */

    addq    $4, %rax
    cmpq    %rcx, %rax
    jb      .Lavx_loop

    vzeroupper

.Lsse_entry:
    /* ---- SSE2 path: 2 elements per iteration ---- */
    movq    %rdi, %rcx
    andq    $-2, %rcx
    cmpq    %rcx, %rax
    jae     .Lscalar

    movdqa  LC_m55(%rip), %xmm4
    movdqa  LC_m33(%rip), %xmm5
    movdqa  LC_m0f(%rip), %xmm6
    pxor    %xmm7, %xmm7

.Lsse_loop:
    movdqu  (%rsi,%rax,8), %xmm0

    /* v -= (v >> 1) & 0x5555... */
    movdqa  %xmm0, %xmm1
    psrlq   $1, %xmm1
    pand    %xmm4, %xmm1
    psubq   %xmm1, %xmm0

    /* v = (v & 0x3333...) + ((v >> 2) & 0x3333...) */
    movdqa  %xmm0, %xmm1
    psrlq   $2, %xmm1
    pand    %xmm5, %xmm0
    pand    %xmm5, %xmm1
    paddq   %xmm1, %xmm0

    /* v = (v + (v >> 4)) & 0x0f0f... */
    movdqa  %xmm0, %xmm1
    psrlq   $4, %xmm1
    paddq   %xmm1, %xmm0
    pand    %xmm6, %xmm0

    /* horizontal byte sum per qword */
    psadbw  %xmm7, %xmm0

    movdqu  %xmm0, (%rdx,%rax,8)

    addq    $2, %rax
    cmpq    %rcx, %rax
    jb      .Lsse_loop

.Lscalar:
    /* ---- scalar SWAR tail: at most 1 element ---- */
    cmpq    %rdi, %rax
    jae     .Ldone

.Lscalar_loop:
    movq    (%rsi,%rax,8), %r8

    movq    %r8, %r9
    shrq    $1, %r9
    movabsq $0x5555555555555555, %r10
    andq    %r10, %r9
    subq    %r9, %r8

    movabsq $0x3333333333333333, %r10
    movq    %r8, %r9
    shrq    $2, %r9
    andq    %r10, %r8
    andq    %r10, %r9
    addq    %r9, %r8

    movq    %r8, %r9
    shrq    $4, %r9
    addq    %r9, %r8
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    andq    %r10, %r8

    movabsq $0x0101010101010101, %r10
    imulq   %r10, %r8
    shrq    $56, %r8

    movq    %r8, (%rdx,%rax,8)

    incq    %rax
    cmpq    %rdi, %rax
    jb      .Lscalar_loop

.Ldone:
    ret
    .cfi_endproc
    .size popcount, .-popcount
    .section .note.GNU-stack,"",@progbits
