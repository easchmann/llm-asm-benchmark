    .text
    .globl popcount
    .type   popcount, @function

/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n
 *   rsi = a
 *   rdx = counts
 *
 * Computes the population count of each 64-bit element of a[] into counts[].
 *
 * Strategy:
 *   - AVX2 path: process 4 quadwords (32 bytes) per iteration using the
 *     classic vpshufb nibble-table algorithm:
 *         lo = v & 0x0f ; hi = (v >> 4) & 0x0f
 *         bytecounts = tbl[lo] + tbl[hi]
 *         vpsadbw against zero horizontally sums each 8-byte group,
 *         giving the per-quadword popcount directly.
 *   - SSE2 path: same idea but with the shift/mask/multiply reduction
 *     (no SSSE3 pshufb assumed in the SSE2-only fallback).
 *   - Scalar tail: standard SWAR popcount in GPRs.
 */

popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    /* Does the CPU support AVX2? Query via CPUID leaf 7. */
    pushq   %rbx
    pushq   %rbp
    movq    %rdi, %rbp              /* save n */

    /* Check CPUID max leaf first. */
    xorl    %eax, %eax
    cpuid
    cmpl    $7, %eax
    jb      .Lno_avx2

    /* OSXSAVE + AVX feature bits (leaf 1, ECX bits 27 and 28). */
    movl    $1, %eax
    xorl    %ecx, %ecx
    cpuid
    movl    %ecx, %ebx
    andl    $0x18000000, %ebx       /* OSXSAVE | AVX */
    cmpl    $0x18000000, %ebx
    jne     .Lno_avx2

    /* XCR0 must have XMM (bit 1) and YMM (bit 2) state enabled. */
    xorl    %ecx, %ecx
    xgetbv
    andl    $0x6, %eax
    cmpl    $0x6, %eax
    jne     .Lno_avx2

    /* AVX2 bit: leaf 7, subleaf 0, EBX bit 5. */
    movl    $7, %eax
    xorl    %ecx, %ecx
    cpuid
    testl   $0x20, %ebx
    jz      .Lno_avx2

    movq    %rbp, %rdi
    popq    %rbp
    popq    %rbx
    jmp     .Lavx2_path

.Lno_avx2:
    movq    %rbp, %rdi
    popq    %rbp
    popq    %rbx
    jmp     .Lsse2_path

/* ------------------------------------------------------------------ */
/* AVX2 implementation: 4 quadwords per iteration (unrolled x2 = 8)    */
/* ------------------------------------------------------------------ */
.Lavx2_path:
    vmovdqa .Lnib_mask(%rip), %ymm6     /* 0x0f broadcast */
    vmovdqa .Lnib_tbl(%rip), %ymm7      /* popcount of 0..15, twice */
    vpxor   %xmm5, %xmm5, %xmm5         /* zero (ymm5) */

    xorq    %rcx, %rcx                  /* i = 0 */

    movq    %rdi, %r8
    subq    $8, %r8                     /* r8 = n - 8 */
    js      .Lavx2_four

.Lavx2_loop8:
    vmovdqu (%rsi,%rcx,8), %ymm0
    vmovdqu 32(%rsi,%rcx,8), %ymm1

    /* --- block 0 --- */
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm6, %ymm0, %ymm0
    vpand   %ymm6, %ymm2, %ymm2
    vpshufb %ymm0, %ymm7, %ymm0
    vpshufb %ymm2, %ymm7, %ymm2
    vpaddb  %ymm2, %ymm0, %ymm0
    vpsadbw %ymm5, %ymm0, %ymm0         /* per-qword sums */

    /* --- block 1 --- */
    vpsrlw  $4, %ymm1, %ymm3
    vpand   %ymm6, %ymm1, %ymm1
    vpand   %ymm6, %ymm3, %ymm3
    vpshufb %ymm1, %ymm7, %ymm1
    vpshufb %ymm3, %ymm7, %ymm3
    vpaddb  %ymm3, %ymm1, %ymm1
    vpsadbw %ymm5, %ymm1, %ymm1

    vmovdqu %ymm0, (%rdx,%rcx,8)
    vmovdqu %ymm1, 32(%rdx,%rcx,8)

    addq    $8, %rcx
    cmpq    %r8, %rcx
    jle     .Lavx2_loop8

.Lavx2_four:
    movq    %rdi, %r8
    subq    $4, %r8                     /* r8 = n - 4 */
    js      .Lavx2_tail
    cmpq    %r8, %rcx
    jg      .Lavx2_tail

.Lavx2_loop4:
    vmovdqu (%rsi,%rcx,8), %ymm0
    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm6, %ymm0, %ymm0
    vpand   %ymm6, %ymm2, %ymm2
    vpshufb %ymm0, %ymm7, %ymm0
    vpshufb %ymm2, %ymm7, %ymm2
    vpaddb  %ymm2, %ymm0, %ymm0
    vpsadbw %ymm5, %ymm0, %ymm0
    vmovdqu %ymm0, (%rdx,%rcx,8)

    addq    $4, %rcx
    cmpq    %r8, %rcx
    jle     .Lavx2_loop4

.Lavx2_tail:
    vzeroupper
    cmpq    %rdi, %rcx
    jae     .Ldone
    jmp     .Lscalar_loop

/* ------------------------------------------------------------------ */
/* SSE2 implementation: 2 quadwords per iteration                      */
/*   SWAR popcount in 128-bit lanes, then psadbw for qword sums.        */
/* ------------------------------------------------------------------ */
.Lsse2_path:
    movdqa  .Lm55(%rip), %xmm4          /* 0x5555... */
    movdqa  .Lm33(%rip), %xmm5          /* 0x3333... */
    movdqa  .Lm0f(%rip), %xmm6          /* 0x0f0f... */
    pxor    %xmm7, %xmm7                /* zero */

    xorq    %rcx, %rcx
    movq    %rdi, %r8
    subq    $2, %r8                     /* r8 = n - 2 */
    js      .Lscalar_loop

.Lsse2_loop:
    movdqu  (%rsi,%rcx,8), %xmm0

    /* v = v - ((v >> 1) & 0x5555...) */
    movdqa  %xmm0, %xmm1
    psrlw   $1, %xmm1
    pand    %xmm4, %xmm1
    psubb   %xmm1, %xmm0

    /* v = (v & 0x3333...) + ((v >> 2) & 0x3333...) */
    movdqa  %xmm0, %xmm1
    psrlw   $2, %xmm1
    pand    %xmm5, %xmm0
    pand    %xmm5, %xmm1
    paddb   %xmm1, %xmm0

    /* v = (v + (v >> 4)) & 0x0f0f... */
    movdqa  %xmm0, %xmm1
    psrlw   $4, %xmm1
    paddb   %xmm1, %xmm0
    pand    %xmm6, %xmm0

    /* horizontal byte sums per quadword */
    psadbw  %xmm7, %xmm0

    movdqu  %xmm0, (%rdx,%rcx,8)

    addq    $2, %rcx
    cmpq    %r8, %rcx
    jle     .Lsse2_loop

    cmpq    %rdi, %rcx
    jae     .Ldone

/* ------------------------------------------------------------------ */
/* Scalar tail: SWAR popcount, one element at a time                   */
/* ------------------------------------------------------------------ */
.Lscalar_loop:
    movq    (%rsi,%rcx,8), %rax

    /* v -= (v >> 1) & 0x5555555555555555 */
    movq    %rax, %r9
    shrq    $1, %r9
    movabsq $0x5555555555555555, %r10
    andq    %r10, %r9
    subq    %r9, %rax

    /* v = (v & 0x3333...) + ((v >> 2) & 0x3333...) */
    movabsq $0x3333333333333333, %r10
    movq    %rax, %r9
    shrq    $2, %r9
    andq    %r10, %rax
    andq    %r10, %r9
    addq    %r9, %rax

    /* v = (v + (v >> 4)) & 0x0f0f... */
    movq    %rax, %r9
    shrq    $4, %r9
    addq    %r9, %rax
    movabsq $0x0f0f0f0f0f0f0f0f, %r10
    andq    %r10, %rax

    /* v = (v * 0x0101010101010101) >> 56 */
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

/* ------------------------------------------------------------------ */
    .section .rodata
    .align 32
.Lnib_mask:
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f
    .byte 0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f,0x0f

    .align 32
.Lnib_tbl:
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4
    .byte 0,1,1,2,1,2,2,3,1,2,2,3,2,3,3,4

    .align 16
.Lm55:
    .quad 0x5555555555555555, 0x5555555555555555
    .align 16
.Lm33:
    .quad 0x3333333333333333, 0x3333333333333333
    .align 16
.Lm0f:
    .quad 0x0f0f0f0f0f0f0f0f, 0x0f0f0f0f0f0f0f0f

    .section .note.GNU-stack,"",@progbits
