.section .text
.globl sort8
.type sort8, @function
sort8:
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
    vblendpd $0xA, %ymm4, %ymm3, %ymm0
    /* S2: compare-swap (0,2) and (1,3) */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm2
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm4
    vblendpd $0xC, %ymm4, %ymm3, %ymm0
    /* S3: compare-swap (1,2) */
    vpermq  $0x4E, %ymm0, %ymm2
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm4
    vblendpd $0xA, %ymm4, %ymm3, %ymm0

    /* Sort ymm1 (S1, S2, S3) */
    vpermq  $0xB1, %ymm1, %ymm2
    vpminsq %ymm2, %ymm1, %ymm3
    vpmaxsq %ymm2, %ymm1, %ymm4
    vblendpd $0xA, %ymm4, %ymm3, %ymm1
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm2
    vpminsq %ymm2, %ymm1, %ymm3
    vpmaxsq %ymm2, %ymm1, %ymm4
    vblendpd $0xC, %ymm4, %ymm3, %ymm1
    vpermq  $0x4E, %ymm1, %ymm2
    vpminsq %ymm2, %ymm1, %ymm3
    vpmaxsq %ymm2, %ymm1, %ymm4
    vblendpd $0xA, %ymm4, %ymm3, %ymm1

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
    vblendpd $0xC, %ymm6, %ymm5, %ymm0
    vperm2i128 $0x01, %ymm1, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm5
    vpmaxsq %ymm4, %ymm1, %ymm6
    vblendpd $0xC, %ymm6, %ymm5, %ymm1

    /* M3: Distance-1 (1,2) in each half + Cross (3,4) */
    /* S3 on ymm0 */
    vpermq  $0x4E, %ymm0, %ymm4
    vpminsq %ymm4, %ymm0, %ymm5
    vpmaxsq %ymm4, %ymm0, %ymm6
    vblendpd $0xA, %ymm6, %ymm5, %ymm0
    /* S3 on ymm1 */
    vpermq  $0x4E, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm5
    vpmaxsq %ymm4, %ymm1, %ymm6
    vblendpd $0xA, %ymm6, %ymm5, %ymm1
    /* Cross compare-swap ymm0[3] vs ymm1[0] */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm4          /* ymm4 = [ymm0[2], ymm0[3], ymm0[0], ymm0[1]] */
    vpermq  $0x01, %ymm4, %ymm4                    /* ymm4[0] = ymm0[3] */
    vperm2i128 $0x20, %ymm1, %ymm1, %ymm5          /* ymm5 = [ymm1[0], ymm1[1], ymm1[0], ymm1[1]] */
    vpminsq %ymm5, %ymm4, %ymm6                    /* ymm6[0] = min(ymm0[3], ymm1[0]) */
    vpmaxsq %ymm5, %ymm4, %ymm7                    /* ymm7[0] = max(ymm0[3], ymm1[0]) */
    vpermq  $0x00, %ymm6, %ymm6                    /* broadcast min */
    vpermq  $0x00, %ymm7, %ymm7                    /* broadcast max */
    /* Blend min into ymm0[3] (high lane, element 1) */
    vperm2i128 $0x01, %ymm0, %ymm0, %ymm4          /* ymm4 low lane = ymm0 high lane = [ymm0[2], ymm0[3]] */
    vblendpd $0x2, %ymm6, %ymm4, %ymm4             /* ymm4 low lane = [ymm0[2], min] */
    vperm2i128 $0x20, %ymm0, %ymm4, %ymm0          /* ymm0 = [ymm0 low, ymm4 low] */
    /* Blend max into ymm1[0] (low lane, element 0) */
    vperm2i128 $0x20, %ymm1, %ymm1, %ymm5          /* ymm5 = [ymm1[0], ymm1[1], ymm1[0], ymm1[1]] */
    vblendpd $0x1, %ymm7, %ymm5, %ymm5             /* ymm5 low lane = [max, ymm1[1]] */
    vperm2i128 $0x30, %ymm5, %ymm1, %ymm1          /* ymm1 = [ymm5 low, ymm1 high] */

    /* M4: Distance-1 adjacent pairs (S1 on ymm0 and ymm1) */
    vpermq  $0xB1, %ymm0, %ymm4
    vpminsq %ymm4, %ymm0, %ymm5
    vpmaxsq %ymm4, %ymm0, %ymm6
    vblendpd $0xA, %ymm6, %ymm5, %ymm0
    vpermq  $0xB1, %ymm1, %ymm4
    vpminsq %ymm4, %ymm1, %ymm5
    vpmaxsq %ymm4, %ymm1, %ymm6
    vblendpd $0xA, %ymm6, %ymm5, %ymm1

    /* ---- Store sorted 8 elements ---- */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    add     $64, %rsi
    dec     %rcx
    jnz     .Lloop

.Ldone:
    ret
.size sort8, .-sort8
