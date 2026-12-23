/*
 * void sort8(long n, long *a)
 *
 * Sorts each consecutive block of 8 int64_t elements of a[] into
 * ascending order, in place.  n is a positive multiple of 8.
 *
 * System V AMD64 ABI:  rdi = n,  rsi = a.
 *
 * Vector phase (AVX2): 4 groups (256 bytes) per iteration.
 *   An 8x4 in-register transpose puts element k of groups g0..g3 in
 *   lanes 0..3 of ymm_k; a 19-comparator Batcher odd-even mergesort
 *   network then sorts all four groups at once (one whole-register
 *   compare-exchange per comparator).  Each comparator is
 *   vpcmpgtq + two vblendvpd + vmovdqa (no vpminsq/vpmaxsq without
 *   AVX-512).  A second transpose + contiguous stores restore data.
 * Scalar phase: the remaining 0..3 groups, sorted one per iteration
 *   with the same network using branchless cmp/cmovg exchanges.
 *
 * No calls.  r12-r15 are used by the scalar path and are saved/restored.
 */

    .text
    .globl  sort8
    .type   sort8, @function

    /* vector compare-exchange: ymm\i = lanewise min, ymm\j = max */
.macro VCE i, j
    vpcmpgtq  %ymm\j, %ymm\i, %ymm8       /* ymm8 = (Ci > Cj), 64-bit signed */
    vblendvpd %ymm8, %ymm\j, %ymm\i, %ymm9/* ymm9 = mask ? Cj : Ci = min   */
    vblendvpd %ymm8, %ymm\i, %ymm\j, %ymm\j/* Cj  = mask ? Ci : Cj = max   */
    vmovdqa   %ymm9, %ymm\i               /* Ci  = min                      */
.endm

    /* scalar compare-exchange: \rx = min, \ry = max (signed 64-bit) */
.macro SCE rx, ry
    movq   \rx, %rax
    cmpq   \ry, \rx                       /* flags from \rx - \ry */
    cmovgq \ry, \rx
    cmovgq %rax, \ry
.endm

sort8:
    pushq   %r12                        /* callee-saved regs used below  */
    pushq   %r13
    pushq   %r14
    pushq   %r15

    leaq    (%rsi,%rdi,8), %rdx     /* rdx = end  = a + 8*n bytes        */
    leaq    -256(%rdx), %rdi        /* rdi = endv = end - 256            */
    leaq    -64(%rdx),  %rcx        /* rcx = ends = end - 64             */

    /* ---------- vector phase: 4 groups (256 B) per iteration -------- */
1:
    cmpq    %rdi, %rsi
    ja      2f                      /* p > endv: fewer than 4 groups left */

    vmovdqu 0(%rsi),   %ymm0        /* R0 = g0.e0-3                      */
    vmovdqu 32(%rsi),  %ymm1        /* R1 = g0.e4-7                      */
    vmovdqu 64(%rsi),  %ymm2        /* R2 = g1.e0-3                      */
    vmovdqu 96(%rsi),  %ymm3        /* R3 = g1.e4-7                      */
    vmovdqu 128(%rsi), %ymm4        /* R4 = g2.e0-3                      */
    vmovdqu 160(%rsi), %ymm5        /* R5 = g2.e4-7                      */
    vmovdqu 192(%rsi), %ymm6        /* R6 = g3.e0-3                      */
    vmovdqu 224(%rsi), %ymm7        /* R7 = g3.e4-7                      */

    /* forward transpose: ymm_k = [g0.e_k, g1.e_k, g2.e_k, g3.e_k]      */
    vpunpcklqdq %ymm2, %ymm0, %ymm8     /* [a0 b0 | a2 b2] */
    vpunpcklqdq %ymm3, %ymm1, %ymm9     /* [a4 b4 | a6 b6] */
    vpunpcklqdq %ymm6, %ymm4, %ymm10    /* [c0 d0 | c2 d2] */
    vpunpcklqdq %ymm7, %ymm5, %ymm11    /* [c4 d4 | c6 d6] */
    vpunpckhqdq %ymm2, %ymm0, %ymm12    /* [a1 b1 | a3 b3] */
    vpunpckhqdq %ymm3, %ymm1, %ymm13    /* [a5 b5 | a7 b7] */
    vpunpckhqdq %ymm6, %ymm4, %ymm14    /* [c1 d1 | c3 d3] */
    vpunpckhqdq %ymm7, %ymm5, %ymm15    /* [c5 d5 | c7 d7] */
    vperm2i128 $0x20, %ymm10, %ymm8,  %ymm0   /* C0 */
    vperm2i128 $0x20, %ymm14, %ymm12, %ymm1   /* C1 */
    vperm2i128 $0x31, %ymm10, %ymm8,  %ymm2   /* C2 */
    vperm2i128 $0x31, %ymm14, %ymm12, %ymm3   /* C3 */
    vperm2i128 $0x20, %ymm11, %ymm9,  %ymm4   /* C4 */
    vperm2i128 $0x20, %ymm15, %ymm13, %ymm5   /* C5 */
    vperm2i128 $0x31, %ymm11, %ymm9,  %ymm6   /* C6 */
    vperm2i128 $0x31, %ymm15, %ymm13, %ymm7   /* C7 */

    /* Batcher odd-even mergesort network for 8 elements (19 CEs)      */
    VCE 0, 1                            /* L1 */
    VCE 2, 3
    VCE 4, 5
    VCE 6, 7
    VCE 0, 2                            /* L2 */
    VCE 1, 3
    VCE 4, 6
    VCE 5, 7
    VCE 1, 2                            /* L3 */
    VCE 5, 6
    VCE 0, 4                            /* L4 */
    VCE 1, 5
    VCE 2, 6
    VCE 3, 7
    VCE 2, 4                            /* L5 */
    VCE 3, 5
    VCE 1, 2                            /* L6 */
    VCE 3, 4
    VCE 5, 6

    /* backward transpose (half-1 outputs go to ymm12-15 so that
     * C4..C7 in ymm4..ymm7 remain intact for half 2)                 */
    vpunpcklqdq %ymm1, %ymm0, %ymm8     /* half 1: C0..C3 */
    vpunpckhqdq %ymm1, %ymm0, %ymm9
    vpunpcklqdq %ymm3, %ymm2, %ymm10
    vpunpckhqdq %ymm3, %ymm2, %ymm11
    vperm2i128 $0x20, %ymm10, %ymm8,  %ymm12  /* R0 = g0.e0-3 */
    vperm2i128 $0x20, %ymm11, %ymm9,  %ymm13  /* R2 = g1.e0-3 */
    vperm2i128 $0x31, %ymm10, %ymm8,  %ymm14  /* R4 = g2.e0-3 */
    vperm2i128 $0x31, %ymm11, %ymm9,  %ymm15  /* R6 = g3.e0-3 */

    vpunpcklqdq %ymm5, %ymm4, %ymm8     /* half 2: C4..C7 */
    vpunpckhqdq %ymm5, %ymm4, %ymm9
    vpunpcklqdq %ymm7, %ymm6, %ymm10
    vpunpckhqdq %ymm7, %ymm6, %ymm11
    vperm2i128 $0x20, %ymm10, %ymm8,  %ymm0   /* R1 = g0.e4-7 */
    vperm2i128 $0x20, %ymm11, %ymm9,  %ymm1   /* R3 = g1.e4-7 */
    vperm2i128 $0x31, %ymm10, %ymm8,  %ymm2   /* R5 = g2.e4-7 */
    vperm2i128 $0x31, %ymm11, %ymm9,  %ymm3   /* R7 = g3.e4-7 */

    vmovdqu %ymm12, 0(%rsi)
    vmovdqu %ymm0,  32(%rsi)
    vmovdqu %ymm13, 64(%rsi)
    vmovdqu %ymm1,  96(%rsi)
    vmovdqu %ymm14, 128(%rsi)
    vmovdqu %ymm2,  160(%rsi)
    vmovdqu %ymm15, 192(%rsi)
    vmovdqu %ymm3,  224(%rsi)

    addq    $256, %rsi
    jmp     1b

    /* ---------- scalar phase: 1 group (64 B) per iteration --------- */
2:
    cmpq    %rcx, %rsi
    ja      3f                      /* p > ends: fewer than 8 longs left */

    movq    0(%rsi),  %r8
    movq    8(%rsi),  %r9
    movq    16(%rsi), %r10
    movq    24(%rsi), %r11
    movq    32(%rsi), %r12
    movq    40(%rsi), %r13
    movq    48(%rsi), %r14
    movq    56(%rsi), %r15

    SCE %r8,  %r9                   /* L1 */
    SCE %r10, %r11
    SCE %r12, %r13
    SCE %r14, %r15
    SCE %r8,  %r10                  /* L2 */
    SCE %r9,  %r11
    SCE %r12, %r14
    SCE %r13, %r15
    SCE %r9,  %r10                  /* L3 */
    SCE %r13, %r14
    SCE %r8,  %r12                  /* L4 */
    SCE %r9,  %r13
    SCE %r10, %r14
    SCE %r11, %r15
    SCE %r10, %r12                  /* L5 */
    SCE %r11, %r13
    SCE %r9,  %r10                  /* L6 */
    SCE %r11, %r12
    SCE %r13, %r14

    movq    %r8,  0(%rsi)
    movq    %r9,  8(%rsi)
    movq    %r10, 16(%rsi)
    movq    %r11, 24(%rsi)
    movq    %r12, 32(%rsi)
    movq    %r13, 40(%rsi)
    movq    %r14, 48(%rsi)
    movq    %r15, 56(%rsi)

    addq    $64, %rsi
    jmp     2b
3:
    popq    %r15                      /* restore callee-saved registers  */
    popq    %r14
    popq    %r13
    popq    %r12
    vzeroupper
    ret
    .size   sort8, .-sort8

    .section .note.GNU-stack,"",@progbits
