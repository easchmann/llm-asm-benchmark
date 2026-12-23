/* sort8.s - AVX2 implementation of the 8-element sorting network */
/* Compile with: gcc -O2 -mavx2 -c sort8.s */

.section .rodata
.align 32
/* Lane masks: all bits set in one 64-bit lane, zero elsewhere */
mask_lane0:
    .quad -1, 0, 0, 0
mask_lane1:
    .quad 0, -1, 0, 0
mask_lane2:
    .quad 0, 0, -1, 0
mask_lane3:
    .quad 0, 0, 0, -1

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

    /* Load lane masks into YMM6-YMM9 (caller-saved) */
    vmovdqa mask_lane0(%rip), %ymm6
    vmovdqa mask_lane1(%rip), %ymm7
    vmovdqa mask_lane2(%rip), %ymm8
    vmovdqa mask_lane3(%rip), %ymm9

.Lloop:
    /* Load 8 elements (64 bytes) into YMM0 (indices 0-3) and YMM1 (indices 4-7) */
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    /* ---- Sorting network: 19 compare-swap steps ---- */
    /* Each step: broadcast the two lanes, min/max, blend back using lane masks */

    /* Step 1: {0,1} in ymm0 */
    vpermq  $0x00, %ymm0, %ymm11
    vpermq  $0x55, %ymm0, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    vpor    %ymm6, %ymm7, %ymm10
    vpandn  %ymm10, %ymm0, %ymm11
    vpand   %ymm6, %ymm13, %ymm12
    vpand   %ymm7, %ymm14, %ymm10
    vpor    %ymm12, %ymm10, %ymm12
    vpor    %ymm11, %ymm12, %ymm0

    /* Step 2: {2,3} in ymm0 */
    vpermq  $0xAA, %ymm0, %ymm11
    vpermq  $0xFF, %ymm0, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    vpor    %ymm8, %ymm9, %ymm10
    vpandn  %ymm10, %ymm0, %ymm11
    vpand   %ymm8, %ymm13, %ymm12
    vpand   %ymm9, %ymm14, %ymm10
    vpor    %ymm12, %ymm10, %ymm12
    vpor    %ymm11, %ymm12, %ymm0

    /* Step 3: {4,5} in ymm1 (lanes 0,1) */
    vpermq  $0x00, %ymm1, %ymm11
    vpermq  $0x55, %ymm1, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    vpor    %ymm6, %ymm7, %ymm10
    vpandn  %ymm10, %ymm1, %ymm11
    vpand   %ymm6, %ymm13, %ymm12
    vpand   %ymm7, %ymm14, %ymm10
    vpor    %ymm12, %ymm10, %ymm12
    vpor    %ymm11, %ymm12, %ymm1

    /* Step 4: {6,7} in ymm1 (lanes 2,3) */
    vpermq  $0xAA, %ymm1, %ymm11
    vpermq  $0xFF, %ymm1, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    vpor    %ymm8, %ymm9, %ymm10
    vpandn  %ymm10, %ymm1, %ymm11
    vpand   %ymm8, %ymm13, %ymm12
    vpand   %ymm9, %ymm14, %ymm10
    vpor    %ymm12, %ymm10, %ymm12
    vpor    %ymm11, %ymm12, %ymm1

    /* Step 5: {0,2} in ymm0 */
    vpermq  $0x00, %ymm0, %ymm11
    vpermq  $0xAA, %ymm0, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    vpor    %ymm6, %ymm8, %ymm10
    vpandn  %ymm10, %ymm0, %ymm11
    vpand   %ymm6, %ymm13, %ymm12
    vpand   %ymm8, %ymm14, %ymm10
    vpor    %ymm12, %ymm10, %ymm12
    vpor    %ymm11, %ymm12, %ymm0

    /* Step 6: {1,3} in ymm0 */
    vpermq  $0x55, %ymm0, %ymm11
    vpermq  $0xFF, %ymm0, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    vpor    %ymm7, %ymm9, %ymm10
    vpandn  %ymm10, %ymm0, %ymm11
    vpand   %ymm7, %ymm13, %ymm12
    vpand   %ymm9, %ymm14, %ymm10
    vpor    %ymm12, %ymm10, %ymm12
    vpor    %ymm11, %ymm12, %ymm0

    /* Step 7: {4,6} in ymm1 */
    vpermq  $0x00, %ymm1, %ymm11
    vpermq  $0xAA, %ymm1, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    vpor    %ymm6, %ymm8, %ymm10
    vpandn  %ymm10, %ymm1, %ymm11
    vpand   %ymm6, %ymm13, %ymm12
    vpand   %ymm8, %ymm14, %ymm10
    vpor    %ymm12, %ymm10, %ymm12
    vpor    %ymm11, %ymm12, %ymm1

    /* Step 8: {5,7} in ymm1 */
    vpermq  $0x55, %ymm1, %ymm11
    vpermq  $0xFF, %ymm1, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    vpor    %ymm7, %ymm9, %ymm10
    vpandn  %ymm10, %ymm1, %ymm11
    vpand   %ymm7, %ymm13, %ymm12
    vpand   %ymm9, %ymm14, %ymm10
    vpor    %ymm12, %ymm10, %ymm12
    vpor    %ymm11, %ymm12, %ymm1

    /* Step 9: {1,2} in ymm0 */
    vpermq  $0x55, %ymm0, %ymm11
    vpermq  $0xAA, %ymm0, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    vpor    %ymm7, %ymm8, %ymm10
    vpandn  %ymm10, %ymm0, %ymm11
    vpand   %ymm7, %ymm13, %ymm12
    vpand   %ymm8, %ymm14, %ymm10
    vpor    %ymm12, %ymm10, %ymm12
    vpor    %ymm11, %ymm12, %ymm0

    /* Step 10: {5,6} in ymm1 */
    vpermq  $0x55, %ymm1, %ymm11
    vpermq  $0xAA, %ymm1, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    vpor    %ymm7, %ymm8, %ymm10
    vpandn  %ymm10, %ymm1, %ymm11
    vpand   %ymm7, %ymm13, %ymm12
    vpand   %ymm8, %ymm14, %ymm10
    vpor    %ymm12, %ymm10, %ymm12
    vpor    %ymm11, %ymm12, %ymm1

    /* Step 11: {0,4} cross */
    vpermq  $0x00, %ymm0, %ymm11
    vpermq  $0x00, %ymm1, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    /* ymm0 lane0 gets min */
    vpandn  %ymm6, %ymm0, %ymm11
    vpand   %ymm6, %ymm13, %ymm12
    vpor    %ymm11, %ymm12, %ymm0
    /* ymm1 lane0 gets max */
    vpandn  %ymm6, %ymm1, %ymm11
    vpand   %ymm6, %ymm14, %ymm12
    vpor    %ymm11, %ymm12, %ymm1

    /* Step 12: {3,7} cross */
    vpermq  $0xFF, %ymm0, %ymm11
    vpermq  $0xFF, %ymm1, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    /* ymm0 lane3 gets min */
    vpandn  %ymm9, %ymm0, %ymm11
    vpand   %ymm9, %ymm13, %ymm12
    vpor    %ymm11, %ymm12, %ymm0
    /* ymm1 lane3 gets max */
    vpandn  %ymm9, %ymm1, %ymm11
    vpand   %ymm9, %ymm14, %ymm12
    vpor    %ymm11, %ymm12, %ymm1

    /* Step 13: {1,5} cross */
    vpermq  $0x55, %ymm0, %ymm11
    vpermq  $0x55, %ymm1, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    /* ymm0 lane1 gets min */
    vpandn  %ymm7, %ymm0, %ymm11
    vpand   %ymm7, %ymm13, %ymm12
    vpor    %ymm11, %ymm12, %ymm0
    /* ymm1 lane1 gets max */
    vpandn  %ymm7, %ymm1, %ymm11
    vpand   %ymm7, %ymm14, %ymm12
    vpor    %ymm11, %ymm12, %ymm1

    /* Step 14: {2,6} cross */
    vpermq  $0xAA, %ymm0, %ymm11
    vpermq  $0xAA, %ymm1, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    /* ymm0 lane2 gets min */
    vpandn  %ymm8, %ymm0, %ymm11
    vpand   %ymm8, %ymm13, %ymm12
    vpor    %ymm11, %ymm12, %ymm0
    /* ymm1 lane2 gets max */
    vpandn  %ymm8, %ymm1, %ymm11
    vpand   %ymm8, %ymm14, %ymm12
    vpor    %ymm11, %ymm12, %ymm1

    /* Step 15: {1,4} cross */
    vpermq  $0x55, %ymm0, %ymm11
    vpermq  $0x00, %ymm1, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    /* ymm0 lane1 gets min */
    vpandn  %ymm7, %ymm0, %ymm11
    vpand   %ymm7, %ymm13, %ymm12
    vpor    %ymm11, %ymm12, %ymm0
    /* ymm1 lane0 gets max */
    vpandn  %ymm6, %ymm1, %ymm11
    vpand   %ymm6, %ymm14, %ymm12
    vpor    %ymm11, %ymm12, %ymm1

    /* Step 16: {3,6} cross */
    vpermq  $0xFF, %ymm0, %ymm11
    vpermq  $0xAA, %ymm1, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    /* ymm0 lane3 gets min */
    vpandn  %ymm9, %ymm0, %ymm11
    vpand   %ymm9, %ymm13, %ymm12
    vpor    %ymm11, %ymm12, %ymm0
    /* ymm1 lane2 gets max */
    vpandn  %ymm8, %ymm1, %ymm11
    vpand   %ymm8, %ymm14, %ymm12
    vpor    %ymm11, %ymm12, %ymm1

    /* Step 17: {2,4} cross */
    vpermq  $0xAA, %ymm0, %ymm11
    vpermq  $0x00, %ymm1, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    /* ymm0 lane2 gets min */
    vpandn  %ymm8, %ymm0, %ymm11
    vpand   %ymm8, %ymm13, %ymm12
    vpor    %ymm11, %ymm12, %ymm0
    /* ymm1 lane0 gets max */
    vpandn  %ymm6, %ymm1, %ymm11
    vpand   %ymm6, %ymm14, %ymm12
    vpor    %ymm11, %ymm12, %ymm1

    /* Step 18: {3,5} cross */
    vpermq  $0xFF, %ymm0, %ymm11
    vpermq  $0x55, %ymm1, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    /* ymm0 lane3 gets min */
    vpandn  %ymm9, %ymm0, %ymm11
    vpand   %ymm9, %ymm13, %ymm12
    vpor    %ymm11, %ymm12, %ymm0
    /* ymm1 lane1 gets max */
    vpandn  %ymm7, %ymm1, %ymm11
    vpand   %ymm7, %ymm14, %ymm12
    vpor    %ymm11, %ymm12, %ymm1

    /* Step 19: {3,4} cross */
    vpermq  $0xFF, %ymm0, %ymm11
    vpermq  $0x00, %ymm1, %ymm12
    vpminsq %ymm11, %ymm12, %ymm13
    vpmaxsq %ymm11, %ymm12, %ymm14
    /* ymm0 lane3 gets min */
    vpandn  %ymm9, %ymm0, %ymm11
    vpand   %ymm9, %ymm13, %ymm12
    vpor    %ymm11, %ymm12, %ymm0
    /* ymm1 lane0 gets max */
    vpandn  %ymm6, %ymm1, %ymm11
    vpand   %ymm6, %ymm14, %ymm12
    vpor    %ymm11, %ymm12, %ymm1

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
