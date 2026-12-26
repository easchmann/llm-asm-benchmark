    .text
    .globl popcount
    .type   popcount, @function

/*
 * void popcount(long n, const unsigned long *a, long *counts)
 *   rdi = n
 *   rsi = a
 *   rdx = counts
 *
 * Per-quadword population count.
 *
 * AVX2 nibble-table algorithm:
 *     lo = v & 0x0f ; hi = (v >> 4) & 0x0f
 *     bytes = tbl[lo] + tbl[hi]       (popcount of each byte, 0..8)
 *     vpsadbw against zero sums each 8-byte group -> per-qword popcount
 * Each byte count is <= 8, so each 8-byte sum is <= 64; psadbw places it in
 * the low 16 bits of the qword and zeroes the rest, which is exactly the
 * desired 64-bit result.
 *
 * Scalar tail uses the standard SWAR popcount.
 * No CPUID dispatch (and hence no cpuid clobbering of rdx/rcx/rsi):
 * AVX2 is explicitly permitted by the requirements.
 *
 * Register use: rdi = n (never clobbered), rsi = a, rdx = counts,
 *               rcx = i, r8/r9/r10/r11/rax = scratch.
 * All of these are caller-saved, so no prologue/epilogue is needed.
 */

popcount:
    testq   %rdi, %rdi
    jle     .Ldone

    vmovdqa .Lnib_mask(%rip), %ymm6     /* 0x0f broadcast */
    vmovdqa .Lnib_tbl(%rip), %ymm7      /* popcount of 0..15, per 128-bit lane */
    vpxor   %xmm5, %xmm5, %xmm5         /* zero */

    xorl    %ecx, %ecx                  /* i = 0 */

    /* ---- main loop: 8 quadwords (64 bytes) per iteration ---- */
    movq    %rdi, %r8
    subq    $8, %r8                     /* r8 = n - 8 (signed) */
    js      .Lcheck4

.Lloop8:
    vmovdqu (%rsi,%rcx,8), %ymm0
    vmovdqu 32(%rsi,%rcx,8), %ymm1

    vpsrlw  $4, %ymm0, %ymm2
    vpand   %ymm6, %ymm0, %ymm0
    vpand   %ymm6, %ymm2, %ymm2
    vpshufb %ymm0, %ymm7, %ymm0
    vpshufb %ymm2, %ymm7, %ymm2
    vpaddb  %ymm2, %ymm0, %ymm0
    vpsadbw %ymm5, %ymm0, %ymm0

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
    jle     .Lloop8

.Lcheck4:
    /* ---- 4 quadwords (32 bytes) per iteration ---- */
    movq    %rdi, %r8
    subq    $4, %r8                     /* r8 = n - 4 (signed) */
    js      .Lvec_done
    cmpq    %r8, %rcx
    jg      .Lvec_done

.Lloop4:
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
    jle     .Lloop4

.Lvec_done:
    vzeroupper
    cmpq    %rdi, %rcx
    jge     .Ldone

/* ------------------------------------------------------------------ */
/* Scalar tail: SWAR popcount, up to 3 remaining elements              */
/*   rdi (n) must stay intact; use rax, r8, r9, r10, r11 as scratch.   */
/* ------------------------------------------------------------------ */
    movabsq $0x5555555555555555, %r9
    movabsq $0x3333333333333333, %r10
    movabsq $0x0f0f0f0f0f0f0f0f, %r11

.Lscalar_loop:
    movq    (%rsi,%rcx,8), %rax

    /* v -= (v >> 1) & 0x5555... */
    movq    %rax, %r8
    shrq    $1, %r8
    andq    %r9, %r8
    subq    %r8, %rax

    /* v = (v & 0x3333...) + ((v >> 2) & 0x3333...) */
    movq    %rax, %r8
    shrq    $2, %r8
    andq    %r10, %rax
    andq    %r10, %r8
    addq    %r8, %rax

    /* v = (v + (v >> 4)) & 0x0f0f... */
    movq    %rax, %r8
    shrq    $4, %r8
    addq    %r8, %rax
    andq    %r11, %rax

    /* v = (v * 0x0101010101010101) >> 56 */
    movabsq $0x0101010101010101, %r8
    imulq   %r8, %rax
    shrq    $56, %rax

    movq    %rax, (%rdx,%rcx,8)

    incq    %rcx
    cmpq    %rdi, %rcx
    jl      .Lscalar_loop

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

    .section .note.GNU-stack,"",@progbits
