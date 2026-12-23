/*
 * sort8: sort each consecutive group of 8 int64 elements in place.
 * Uses AVX2 (256-bit YMM registers) for vectorized sorting network.
 * System V AMD64 ABI: n in RDI, a in RSI.
 */
.section .text
.align 16
.globl sort8
.type sort8, @function

sort8:
    /* rcx = n / 8 (number of groups) */
    mov     %rdi, %rcx
    shr     $3, %rcx
    test    %rcx, %rcx
    jz      .Lend

    .p2align 4
.Lloop:
    /* Load 8 elements (two YMM registers) */
    vmovdqu (%rsi), %ymm0           // lanes 0-3
    vmovdqu 32(%rsi), %ymm1         // lanes 4-7

    /* ---------- Sort each half (4-element sorting network) ---------- */
    /* ----- YMM0: stage 1 (compare 0-1, 2-3) ----- */
    vpermq      $0xB1, %ymm0, %ymm2
    vpminsq     %ymm0, %ymm2, %ymm3
    vpmaxsq     %ymm0, %ymm2, %ymm4
    vblendpd    $0xA, %ymm4, %ymm3, %ymm0

    /* ----- YMM0: stage 2 (compare 0-2, 1-3) ----- */
    vperm2i128  $0x01, %ymm0, %ymm0, %ymm2
    vpminsq     %ymm0, %ymm2, %ymm3
    vpmaxsq     %ymm0, %ymm2, %ymm4
    vblendpd    $0xC, %ymm4, %ymm3, %ymm0

    /* ----- YMM0: stage 3 (compare 1-2) ----- */
    vperm2i128  $0x01, %ymm0, %ymm0, %ymm2
    vpermq      $0xE1, %ymm2, %ymm2
    vpminsq     %ymm0, %ymm2, %ymm3
    vpmaxsq     %ymm0, %ymm2, %ymm4
    vpermq      $0xE1, %ymm4, %ymm4
    vperm2i128  $0x01, %ymm4, %ymm4, %ymm5
    vblendpd    $0x2, %ymm3, %ymm0, %ymm0
    vblendpd    $0x4, %ymm5, %ymm0, %ymm0

    /* ----- YMM1: stage 1 ----- */
    vpermq      $0xB1, %ymm1, %ymm2
    vpminsq     %ymm1, %ymm2, %ymm3
    vpmaxsq     %ymm1, %ymm2, %ymm4
    vblendpd    $0xA, %ymm4, %ymm3, %ymm1

    /* ----- YMM1: stage 2 ----- */
    vperm2i128  $0x01, %ymm1, %ymm1, %ymm2
    vpminsq     %ymm1, %ymm2, %ymm3
    vpmaxsq     %ymm1, %ymm2, %ymm4
    vblendpd    $0xC, %ymm4, %ymm3, %ymm1

    /* ----- YMM1: stage 3 ----- */
    vperm2i128  $0x01, %ymm1, %ymm1, %ymm2
    vpermq      $0xE1, %ymm2, %ymm2
    vpminsq     %ymm1, %ymm2, %ymm3
    vpmaxsq     %ymm1, %ymm2, %ymm4
    vpermq      $0xE1, %ymm4, %ymm4
    vperm2i128  $0x01, %ymm4, %ymm4, %ymm5
    vblendpd    $0x2, %ymm3, %ymm1, %ymm1
    vblendpd    $0x4, %ymm5, %ymm1, %ymm1

    /* ---------- Merge two sorted halves (5-stage merge network) ---------- */
    /* ----- Stage 1: compare corresponding lanes (0-4,1-5,2-6,3-7) ----- */
    vpmaxsq     %ymm0, %ymm1, %ymm2
    vpminsq     %ymm0, %ymm1, %ymm0
    vmovdqa     %ymm2, %ymm1

    /* ----- Stage 2: (0-2,1-3) in each register ----- */
    /* YMM0 */
    vperm2i128  $0x01, %ymm0, %ymm0, %ymm2
    vpminsq     %ymm0, %ymm2, %ymm3
    vpmaxsq     %ymm0, %ymm2, %ymm4
    vblendpd    $0xC, %ymm4, %ymm3, %ymm0
    /* YMM1 */
    vperm2i128  $0x01, %ymm1, %ymm1, %ymm2
    vpminsq     %ymm1, %ymm2, %ymm3
    vpmaxsq     %ymm1, %ymm2, %ymm4
    vblendpd    $0xC, %ymm4, %ymm3, %ymm1

    /* ----- Stage 3: (1-2) in each register ----- */
    /* YMM0 */
    vperm2i128  $0x01, %ymm0, %ymm0, %ymm2
    vpermq      $0xE1, %ymm2, %ymm2
    vpminsq     %ymm0, %ymm2, %ymm3
    vpmaxsq     %ymm0, %ymm2, %ymm4
    vpermq      $0xE1, %ymm4, %ymm4
    vperm2i128  $0x01, %ymm4, %ymm4, %ymm5
    vblendpd    $0x2, %ymm3, %ymm0, %ymm0
    vblendpd    $0x4, %ymm5, %ymm0, %ymm0
    /* YMM1 */
    vperm2i128  $0x01, %ymm1, %ymm1, %ymm2
    vpermq      $0xE1, %ymm2, %ymm2
    vpminsq     %ymm1, %ymm2, %ymm3
    vpmaxsq     %ymm1, %ymm2, %ymm4
    vpermq      $0xE1, %ymm4, %ymm4
    vperm2i128  $0x01, %ymm4, %ymm4, %ymm5
    vblendpd    $0x2, %ymm3, %ymm1, %ymm1
    vblendpd    $0x4, %ymm5, %ymm1, %ymm1

    /* ----- Stage 4: cross-register (2-4, 3-5) ----- */
    vperm2i128  $0x01, %ymm0, %ymm0, %ymm2   // ymm2 = [a2,a3,a0,a1]
    vpminsq     %ymm2, %ymm1, %ymm3           // mins in lanes 0,1
    vpmaxsq     %ymm2, %ymm1, %ymm4           // maxes in lanes 0,1
    vperm2i128  $0x01, %ymm3, %ymm3, %ymm5    // move mins to lanes 2,3
    vblendpd    $0xC, %ymm5, %ymm0, %ymm0     // ymm0[2,3] = mins
    vblendpd    $0x3, %ymm4, %ymm1, %ymm1     // ymm1[0,1] = maxes

    /* ----- Stage 5: cross-register (3-4) ----- */
    vperm2i128  $0x01, %ymm0, %ymm0, %ymm2   // ymm2 = [a2,a3,a0,a1]
    vpermq      $0xE1, %ymm2, %ymm2           // ymm2 = [a3,a2,a0,a1] (a3 in lane0)
    vpminsq     %ymm2, %ymm1, %ymm3           // min in lane0
    vpmaxsq     %ymm2, %ymm1, %ymm4           // max in lane0
    vpermq      $0x00, %ymm3, %ymm3           // broadcast min
    vblendpd    $0x8, %ymm3, %ymm0, %ymm0     // ymm0[3] = min
    vpermq      $0x00, %ymm4, %ymm4           // broadcast max
    vblendpd    $0x1, %ymm4, %ymm1, %ymm1     // ymm1[0] = max

    /* ---------- Store sorted group ---------- */
    vmovdqu     %ymm0, (%rsi)
    vmovdqu     %ymm1, 32(%rsi)

    /* Next group */
    add         $64, %rsi
    dec         %rcx
    jnz         .Lloop

.Lend:
    ret

.size sort8, .-sort8
