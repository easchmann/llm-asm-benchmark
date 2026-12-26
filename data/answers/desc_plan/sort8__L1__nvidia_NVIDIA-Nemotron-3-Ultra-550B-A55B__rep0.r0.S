/* 
 * sort8: in-place sort of each consecutive group of 8 signed 64-bit integers.
 * 
 * void sort8(long n, long *a);
 * 
 * n must be a positive multiple of 8.
 * Uses AVX2 instructions.
 */
.section .text
.global sort8
.type sort8, @function
sort8:
    /* Load constant blend masks */
    vmovdqa mask_adj(%rip),    %ymm4    # 0, -1, 0, -1   (adjacent pairs)
    vmovdqa mask_cross(%rip),  %ymm5    # 0, 0, -1, -1   (cross pairs)
    vmovdqa mask_lane0(%rip),  %ymm6    # -1, 0, 0, 0    (lane 0)
    vmovdqa mask_lane1(%rip),  %ymm7    # 0, -1, 0, 0    (lane 1)
    vmovdqa mask_lane2(%rip),  %ymm8    # 0, 0, -1, 0    (lane 2)
    vmovdqa mask_lane3(%rip),  %ymm9    # 0, 0, 0, -1    (lane 3)

    /* Loop counter: number of groups = n / 8 */
    mov     %rdi, %rcx
    shr     $3, %rcx
    test    %rcx, %rcx
    jz      .Lexit

.Lloop:
    /* Load 8 elements (64 bytes) into ymm0 (lanes 0-3) and ymm1 (lanes 4-7) */
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    /* ---------- Phase A: sort each half (4-element sorting network) ---------- */
    /* Sort ymm0 */
    vpermq  $0xB1, %ymm0, %ymm2          # swap (0,1) and (2,3)
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm2
    vblendvpd %ymm4, %ymm3, %ymm2, %ymm0 # adjacent-pair blend

    vpermq  $0x4E, %ymm0, %ymm2          # swap (0,2) and (1,3)
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm2
    vblendvpd %ymm5, %ymm3, %ymm2, %ymm0 # cross-pair blend

    vpermq  $0xD4, %ymm0, %ymm2          # swap (1,2)
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm2
    vblendvpd %ymm8, %ymm3, %ymm2, %ymm0 # lane2 mask

    /* Sort ymm1 (identical sequence) */
    vpermq  $0xB1, %ymm1, %ymm2
    vpminsq %ymm2, %ymm1, %ymm3
    vpmaxsq %ymm2, %ymm1, %ymm2
    vblendvpd %ymm4, %ymm3, %ymm2, %ymm1

    vpermq  $0x4E, %ymm1, %ymm2
    vpminsq %ymm2, %ymm1, %ymm3
    vpmaxsq %ymm2, %ymm1, %ymm2
    vblendvpd %ymm5, %ymm3, %ymm2, %ymm1

    vpermq  $0xD4, %ymm1, %ymm2
    vpminsq %ymm2, %ymm1, %ymm3
    vpmaxsq %ymm2, %ymm1, %ymm2
    vblendvpd %ymm8, %ymm3, %ymm2, %ymm1

    /* ---------- Phase B: merge the two sorted halves (4-4 merge network) ------ */
    /* Stage 4: (0,4) (1,5) (2,6) (3,7) */
    vpminsq %ymm1, %ymm0, %ymm2
    vpmaxsq %ymm1, %ymm0, %ymm3
    vmovdqa %ymm2, %ymm0
    vmovdqa %ymm3, %ymm1

    /* Stage 5: (2,4) and (3,5) */
    /* (2,4): ymm0[2] with ymm1[0] */
    vpermq  $0xC4, %ymm1, %ymm2          # move lane0 -> lane2
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm2
    vblendvpd %ymm8, %ymm0, %ymm3, %ymm0 # mask lane2
    vpermq  $0xEA, %ymm2, %ymm2          # move lane2 -> lane0
    vblendvpd %ymm6, %ymm1, %ymm2, %ymm1 # mask lane0

    /* (3,5): ymm0[3] with ymm1[1] */
    vpermq  $0x64, %ymm1, %ymm2          # move lane1 -> lane3
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm2
    vblendvpd %ymm9, %ymm0, %ymm3, %ymm0 # mask lane3
    vpermq  $0xEC, %ymm2, %ymm2          # move lane3 -> lane1
    vblendvpd %ymm7, %ymm1, %ymm2, %ymm1 # mask lane1

    /* Stage 6: (1,2) in ymm0, (3,4) cross, (5,6) in ymm1 */
    /* (1,2) in ymm0 */
    vpermq  $0xD4, %ymm0, %ymm2
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm2
    vblendvpd %ymm8, %ymm3, %ymm2, %ymm0

    /* (3,4) cross: ymm0[3] with ymm1[0] */
    vpermq  $0x24, %ymm1, %ymm2          # move lane0 -> lane3
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm2
    vblendvpd %ymm9, %ymm0, %ymm3, %ymm0
    vpermq  $0xEB, %ymm2, %ymm2          # move lane3 -> lane0
    vblendvpd %ymm6, %ymm1, %ymm2, %ymm1

    /* (5,6) in ymm1 (lanes 1,2) */
    vpermq  $0xD4, %ymm1, %ymm2
    vpminsq %ymm2, %ymm1, %ymm3
    vpmaxsq %ymm2, %ymm1, %ymm2
    vblendvpd %ymm8, %ymm3, %ymm2, %ymm1

    /* Stage 7: (2,3) in ymm0, (4,5) in ymm1 */
    /* (2,3) in ymm0 */
    vpermq  $0xB4, %ymm0, %ymm2
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm2
    vblendvpd %ymm9, %ymm3, %ymm2, %ymm0

    /* (4,5) in ymm1 (lanes 0,1) */
    vpermq  $0xE1, %ymm1, %ymm2
    vpminsq %ymm2, %ymm1, %ymm3
    vpmaxsq %ymm2, %ymm1, %ymm2
    vblendvpd %ymm7, %ymm3, %ymm2, %ymm1

    /* Stage 8: (3,4) cross: ymm0[3] with ymm1[0] */
    vpermq  $0x24, %ymm1, %ymm2
    vpminsq %ymm2, %ymm0, %ymm3
    vpmaxsq %ymm2, %ymm0, %ymm2
    vblendvpd %ymm9, %ymm0, %ymm3, %ymm0
    vpermq  $0xEB, %ymm2, %ymm2
    vblendvpd %ymm6, %ymm1, %ymm2, %ymm1

    /* Store sorted group back to memory */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    /* Advance to next group */
    add     $64, %rsi
    dec     %rcx
    jnz     .Lloop

.Lexit:
    vzeroupper
    ret

.section .rodata
.align 32
mask_adj:    .quad 0, -1, 0, -1        # adjacent pairs (0,1) and (2,3)
mask_cross:  .quad 0, 0, -1, -1        # cross pairs (0,2) and (1,3)
mask_lane0:  .quad -1, 0, 0, 0         # lane 0 only
mask_lane1:  .quad 0, -1, 0, 0         # lane 1 only
mask_lane2:  .quad 0, 0, -1, 0         # lane 2 only
mask_lane3:  .quad 0, 0, 0, -1         # lane 3 only
