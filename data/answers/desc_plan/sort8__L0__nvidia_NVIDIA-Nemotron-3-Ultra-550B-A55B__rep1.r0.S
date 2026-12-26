/* sort8.s - AVX2 implementation of the 8-element sorting network */
/* Compile with: gcc -O2 -mavx2 -c sort8.s */

.section .rodata
.align 32
/* Masks for vblendvpd: sign bit set in a single lane (0-3) */
mask_lane0:
    .quad 0x8000000000000000, 0, 0, 0
mask_lane1:
    .quad 0, 0x8000000000000000, 0, 0
mask_lane2:
    .quad 0, 0, 0x8000000000000000, 0
mask_lane3:
    .quad 0, 0, 0, 0x8000000000000000

.section .text
.globl sort8
.type sort8, @function
sort8:
    /* Arguments: rdi = n (multiple of 8), rsi = a (pointer to long[]) */
    /* Compute loop count = n / 8 */
    mov     %rdi, %rcx
    shr     $3, %rcx
    test    %rcx, %rcx
    jz      .Lreturn

    /* Load blend masks into YMM6-YMM9 (caller-saved, no need to preserve) */
    vmovdqa mask_lane0(%rip), %ymm6
    vmovdqa mask_lane1(%rip), %ymm7
    vmovdqa mask_lane2(%rip), %ymm8
    vmovdqa mask_lane3(%rip), %ymm9

.Lloop:
    /* Load 8 elements (64 bytes) into YMM0 (indices 0-3) and YMM1 (indices 4-7) */
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    /* ---- Sorting network: 19 compare-swap steps ---- */
    /* Each step: broadcast the two lanes, min/max, blend back */
    /* Step 1: {0,1} */
    vpermq  $0x00, %ymm0, %ymm2
    vpermq  $0x55, %ymm0, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm0, %ymm4, %ymm6, %ymm0
    vblendvpd %ymm0, %ymm5, %ymm7, %ymm0

    /* Step 2: {2,3} */
    vpermq  $0xAA, %ymm0, %ymm2
    vpermq  $0xFF, %ymm0, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm0, %ymm4, %ymm8, %ymm0
    vblendvpd %ymm0, %ymm5, %ymm9, %ymm0

    /* Step 3: {4,5} */
    vpermq  $0x00, %ymm1, %ymm2
    vpermq  $0x55, %ymm1, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm1, %ymm4, %ymm6, %ymm1
    vblendvpd %ymm1, %ymm5, %ymm7, %ymm1

    /* Step 4: {6,7} */
    vpermq  $0xAA, %ymm1, %ymm2
    vpermq  $0xFF, %ymm1, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm1, %ymm4, %ymm8, %ymm1
    vblendvpd %ymm1, %ymm5, %ymm9, %ymm1

    /* Step 5: {0,2} */
    vpermq  $0x00, %ymm0, %ymm2
    vpermq  $0xAA, %ymm0, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm0, %ymm4, %ymm6, %ymm0
    vblendvpd %ymm0, %ymm5, %ymm8, %ymm0

    /* Step 6: {1,3} */
    vpermq  $0x55, %ymm0, %ymm2
    vpermq  $0xFF, %ymm0, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm0, %ymm4, %ymm7, %ymm0
    vblendvpd %ymm0, %ymm5, %ymm9, %ymm0

    /* Step 7: {4,6} */
    vpermq  $0x00, %ymm1, %ymm2
    vpermq  $0xAA, %ymm1, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm1, %ymm4, %ymm6, %ymm1
    vblendvpd %ymm1, %ymm5, %ymm8, %ymm1

    /* Step 8: {5,7} */
    vpermq  $0x55, %ymm1, %ymm2
    vpermq  $0xFF, %ymm1, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm1, %ymm4, %ymm7, %ymm1
    vblendvpd %ymm1, %ymm5, %ymm9, %ymm1

    /* Step 9: {1,2} */
    vpermq  $0x55, %ymm0, %ymm2
    vpermq  $0xAA, %ymm0, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm0, %ymm4, %ymm7, %ymm0
    vblendvpd %ymm0, %ymm5, %ymm8, %ymm0

    /* Step 10: {5,6} */
    vpermq  $0x55, %ymm1, %ymm2
    vpermq  $0xAA, %ymm1, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm1, %ymm4, %ymm7, %ymm1
    vblendvpd %ymm1, %ymm5, %ymm8, %ymm1

    /* Step 11: {0,4} */
    vpermq  $0x00, %ymm0, %ymm2
    vpermq  $0x00, %ymm1, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm0, %ymm4, %ymm6, %ymm0
    vblendvpd %ymm1, %ymm5, %ymm6, %ymm1

    /* Step 12: {3,7} */
    vpermq  $0xFF, %ymm0, %ymm2
    vpermq  $0xFF, %ymm1, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm0, %ymm4, %ymm9, %ymm0
    vblendvpd %ymm1, %ymm5, %ymm9, %ymm1

    /* Step 13: {1,5} */
    vpermq  $0x55, %ymm0, %ymm2
    vpermq  $0x55, %ymm1, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm0, %ymm4, %ymm7, %ymm0
    vblendvpd %ymm1, %ymm5, %ymm7, %ymm1

    /* Step 14: {2,6} */
    vpermq  $0xAA, %ymm0, %ymm2
    vpermq  $0xAA, %ymm1, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm0, %ymm4, %ymm8, %ymm0
    vblendvpd %ymm1, %ymm5, %ymm8, %ymm1

    /* Step 15: {1,4} */
    vpermq  $0x55, %ymm0, %ymm2
    vpermq  $0x00, %ymm1, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm0, %ymm4, %ymm7, %ymm0
    vblendvpd %ymm1, %ymm5, %ymm6, %ymm1

    /* Step 16: {3,6} */
    vpermq  $0xFF, %ymm0, %ymm2
    vpermq  $0xAA, %ymm1, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm0, %ymm4, %ymm9, %ymm0
    vblendvpd %ymm1, %ymm5, %ymm8, %ymm1

    /* Step 17: {2,4} */
    vpermq  $0xAA, %ymm0, %ymm2
    vpermq  $0x00, %ymm1, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm0, %ymm4, %ymm8, %ymm0
    vblendvpd %ymm1, %ymm5, %ymm6, %ymm1

    /* Step 18: {3,5} */
    vpermq  $0xFF, %ymm0, %ymm2
    vpermq  $0x55, %ymm1, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm0, %ymm4, %ymm9, %ymm0
    vblendvpd %ymm1, %ymm5, %ymm7, %ymm1

    /* Step 19: {3,4} */
    vpermq  $0xFF, %ymm0, %ymm2
    vpermq  $0x00, %ymm1, %ymm3
    vpminsq %ymm2, %ymm3, %ymm4
    vpmaxsq %ymm2, %ymm3, %ymm5
    vblendvpd %ymm0, %ymm4, %ymm9, %ymm0
    vblendvpd %ymm1, %ymm5, %ymm6, %ymm1

    /* Store results back */
    vmovdqu %ymm0, (%rsi)
    vmovdqu %ymm1, 32(%rsi)

    /* Advance pointer and loop */
    add     $64, %rsi
    dec     %rcx
    jnz     .Lloop

.Lreturn:
    ret
.size sort8, .-sort8
