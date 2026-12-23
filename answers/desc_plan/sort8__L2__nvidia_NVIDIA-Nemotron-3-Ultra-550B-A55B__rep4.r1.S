.section .rodata
.align 32
mask_lane0:
    .quad -1, 0, 0, 0
mask_lane3:
    .quad 0, 0, 0, -1

.section .text
.globl sort8
.type sort8, @function
sort8:
    /* Load blend masks for cross-lane compare-swap (3,4) */
    vmovdqa mask_lane0(%rip), %ymm12
    vmovdqa mask_lane3(%rip), %ymm13

    /* rcx = n / 8 (number of groups) */
    mov     %rdi, %rcx
    shr     $3, %rcx
    test    %rcx, %rcx
    jz      .Ldone

.Lloop:
    /* ---- Load 8 elements (64 bytes) ---- */
    vmovdqu (%rsi), %ymm0          /* elements 0-3 */
    vmovdqu 32(%rsi), %ymm1        /* elements 4-7 */

    /* ---- Phase 1: Sort each half (4 elements) independently ---- */
    /* Sort ymm0 (S1, S2, S3) */
    /* S1: compare-swap (0,1) and (2,3) */
    vpermq  $0xB1, %ymm0, %ymm2
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm4
    vshufpd $0x22, %ymm4, %ymm3, %ymm0
    /* S2: compare-swap (0,2) and (1,3) */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm4
    vperm2i128 $0x20, %ymm4, %ymm3, %ymm0
    /* S3: compare-swap (1,2) */
    vpermq  $0xD4, %ymm0, %ymm2
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm4
    vperm2i128 $0x30, %ymm4, %ymm3, %ymm0

    /* Sort ymm1 (S1, S2, S3) */
    vpermq  $0xB1, %ymm1, %ymm2
    vpminsq %ymm2, %ymm1, %ymm3
    vpmaxsq %ymm2, %ymm1, %ymm4
    vshufpd $0x22, %ymm4, %ymm3, %ymm1
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2
    vpminsq %ymm2, %ymm1, %ymm3
    vpmaxsq %ymm2, %ymm1, %ymm4
    vperm2i128 $0x20, %ymm4, %ymm3, %ymm1
    vpermq  $0xD4, %ymm1, %ymm2
    vpminsq %ymm2, %ymm1, %ymm3
    vpmaxsq %ymm2, %ymm1, %ymm4
    vperm2i128 $0x30, %ymm4, %ymm3, %ymm1

    /* ---- Phase 2: Merge two sorted halves (odd-even merge) ---- */
    /* M1: Distance-4 compare-swap (i, i+4) */
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    vmovdqa %ymm2, %ymm0
    vmovdqa %ymm3, %ymm1

    /* M2: Distance-2 within each half (S2 on ymm0 and ymm1) */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm4
    vpminsq %ymm4, %ymm0, %ymm5
    vpmaxsq %ymm4, %ymm0, %ymm6
    vperm2i128 $0x20, %ymm6, %ymm5, %ymm0
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm5
    vpmaxsq %ymm4, %ymm1, %ymm6
    vperm2i128 $0x20, %ymm6, %ymm5, %ymm1

    /* M3: Distance-1 (1,2) in each half + Cross (3,4) */
    /* S3 on ymm0 */
    vpermq  $0xD4, %ymm0, %ymm4
    vpminsq %ymm4, %ymm0, %ymm5
    vpmaxsq %ymm4, %ymm0, %ymm6
    vperm2i128 $0x30, %ymm6, %ymm5, %ymm0
    /* S3 on ymm1 */
    vpermq  $0xD4, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm5
    vpmaxsq %ymm4, %ymm1, %ymm6
    vperm2i128 $0x30, %ymm6, %ymm5, %ymm1
    /* Cross compare-swap ymm0[3] vs ymm1[0] */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm4
    vpermq  $0xE1, %ymm4, %ymm4          /* ymm4[0] = ymm0[3] */
    vpminsq %ymm1, %ymm4, %ymm5          /* ymm5[0] = min */
    vpmaxsq %ymm1, %ymm4, %ymm6          /* ymm6[0] = max */
    vpermq  $0x00, %ymm5, %ymm5          /* broadcast min */
    vpermq  $0x00, %ymm6, %ymm6          /* broadcast max */
    vblendvpd %ymm13, %ymm5, %ymm0, %ymm0 /* blend min into ymm0[3] */
    vblendvpd %ymm12, %ymm6, %ymm1, %ymm1 /* blend max into ymm1[0] */

    /* M4: Distance-1 adjacent pairs (S1 on ymm0 and ymm1) */
    vpermq  $0xB1, %ymm0, %ymm4
    vpminsq %ymm4, %ymm0, %ymm5
    vpmaxsq %ymm4, %ymm0, %ymm6
    vshufpd $0x22, %ymm6, %ymm5, %ymm0
    vpermq  $0xB1, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm5
    vpmaxsq %ymm4, %ymm1, %ymm6
    vshufpd $0x22, %ymm6, %ymm5, %ymm1

    /* M5: Distance-1 (1,2) in each half + Cross (3,4) */
    /* S3 on ymm0 */
    vpermq  $0xD4, %ymm0, %ymm4
    vpminsq %ymm4, %ymm0, %ymm5
    vpmaxsq %ymm4, %ymm0, %ymm6
    vperm2i128 $0x30, %ymm6, %ymm5, %ymm0
    /* S3 on ymm1 */
    vpermq  $0xD4, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm5
    vpmaxsq %ymm4, %ymm1, %ymm6
    vperm2i128 $0x30, %ymm6, %ymm5, %ymm1
    /* Cross compare-swap ymm0[3] vs ymm1[0] */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm4
    vpermq  $0xE1, %ymm4, %ymm4
    vpminsq %ymm1, %ymm4, %ymm5
    vpmaxsq %ymm1, %ymm4, %ymm6
    vpermq  $0x00, %ymm5, %ymm5
    vpermq  $0x00, %ymm6, %ymm6
    vblendvpd %ymm13, %ymm5, %ymm0, %ymm0
    vblendvpd %ymm12, %ymm6, %ymm1, %ymm1

    /* ---- Store sorted 8 elements ---- */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    add     $64, %rsi
    dec     %rcx
    jnz     .Lloop

.Ldone:
    ret
.size sort8, .-sort8
